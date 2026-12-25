/* Keep security.selinux xattrs across an unsquashfs/mksquashfs round trip.
 * The host policy rejects the installer image's labels (lsetxattr returns
 * EINVAL). Remember the original bytes and hand them back to mksquashfs. */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/xattr.h>
#include <unistd.h>

static int (*real_lsetxattr)(const char *, const char *, const void *, size_t, int);
static ssize_t (*real_lgetxattr)(const char *, const char *, void *, size_t);
static ssize_t (*real_llistxattr)(const char *, char *, size_t);

static const char name_selinux[] = "security.selinux";

static void init_syms(void) {
  if (real_lsetxattr) return;
  real_lsetxattr = dlsym(RTLD_NEXT, "lsetxattr");
  real_lgetxattr = dlsym(RTLD_NEXT, "lgetxattr");
  real_llistxattr = dlsym(RTLD_NEXT, "llistxattr");
}

static int store_path(const char *path, char *out, size_t outlen) {
  const char *root = getenv("SELINUX_XATTR_STORE");
  if (!root || !path || path[0] != '/') return -1;
  if (snprintf(out, outlen, "%s%s.selinux", root, path) >= (int)outlen) return -1;
  return 0;
}

static int mkdir_parents(char *file) {
  char *slash = strrchr(file, '/');
  if (!slash) return -1;
  *slash = '\0';
  char *cursor = file;
  while ((cursor = strchr(cursor + 1, '/')) != NULL) {
    *cursor = '\0';
    if (mkdir(file, 0755) != 0 && errno != EEXIST) {
      *cursor = '/';
      *slash = '/';
      return -1;
    }
    *cursor = '/';
  }
  if (mkdir(file, 0755) != 0 && errno != EEXIST) {
    *slash = '/';
    return -1;
  }
  *slash = '/';
  return 0;
}

static int save_value(const char *path, const void *value, size_t size) {
  char file[4096];
  if (store_path(path, file, sizeof file) != 0) return -1;
  if (mkdir_parents(file) != 0) return -1;
  FILE *fp = fopen(file, "wb");
  if (!fp) return -1;
  int ok = fwrite(value, 1, size, fp) == size;
  if (fclose(fp) != 0) ok = 0;
  return ok ? 0 : -1;
}

static ssize_t load_value(const char *path, void *value, size_t size) {
  char file[4096];
  if (store_path(path, file, sizeof file) != 0) {
    errno = ENOENT;
    return -1;
  }
  FILE *fp = fopen(file, "rb");
  if (!fp) {
    errno = ENODATA;
    return -1;
  }
  if (fseek(fp, 0, SEEK_END) != 0) {
    fclose(fp);
    errno = EIO;
    return -1;
  }
  long len = ftell(fp);
  if (len < 0) {
    fclose(fp);
    errno = EIO;
    return -1;
  }
  if (size == 0 || value == NULL) {
    fclose(fp);
    return (ssize_t)len;
  }
  if ((size_t)len > size) {
    fclose(fp);
    errno = ERANGE;
    return -1;
  }
  rewind(fp);
  size_t n = fread(value, 1, (size_t)len, fp);
  fclose(fp);
  if (n != (size_t)len) {
    errno = EIO;
    return -1;
  }
  return (ssize_t)len;
}

static int list_has_selinux(const char *list, ssize_t len) {
  ssize_t i = 0;
  while (i < len) {
    if (strcmp(list + i, name_selinux) == 0) return 1;
    i += (ssize_t)strlen(list + i) + 1;
  }
  return 0;
}

int lsetxattr(const char *path, const char *name, const void *value, size_t size, int flags) {
  init_syms();
  if (name && strcmp(name, name_selinux) == 0) {
    if (save_value(path, value, size) != 0) {
      errno = EIO;
      return -1;
    }
    return 0;
  }
  return real_lsetxattr(path, name, value, size, flags);
}

ssize_t lgetxattr(const char *path, const char *name, void *value, size_t size) {
  init_syms();
  if (name && strcmp(name, name_selinux) == 0) {
    ssize_t saved = load_value(path, value, size);
    if (saved >= 0 || errno != ENODATA) return saved;
  }
  return real_lgetxattr(path, name, value, size);
}

ssize_t llistxattr(const char *path, char *list, size_t size) {
  init_syms();
  char saved_probe;
  int have = load_value(path, &saved_probe, 0) >= 0 || errno == ERANGE;
  if (!have) return real_llistxattr(path, list, size);

  char *tmp = NULL;
  ssize_t n = real_llistxattr(path, NULL, 0);
  if (n < 0) {
    if (errno != ENODATA && errno != EOPNOTSUPP) return -1;
    n = 0;
  } else if (n > 0) {
    tmp = malloc((size_t)n);
    if (!tmp) return -1;
    ssize_t got = real_llistxattr(path, tmp, (size_t)n);
    if (got < 0) {
      free(tmp);
      return -1;
    }
    n = got;
  }
  int present = n > 0 && list_has_selinux(tmp, n);
  size_t extra = present ? 0 : sizeof name_selinux;
  size_t total = (size_t)n + extra;
  if (size == 0 || list == NULL) {
    free(tmp);
    return (ssize_t)total;
  }
  if (size < total) {
    free(tmp);
    errno = ERANGE;
    return -1;
  }
  if (n > 0) memcpy(list, tmp, (size_t)n);
  if (extra) memcpy(list + n, name_selinux, extra);
  free(tmp);
  return (ssize_t)total;
}
