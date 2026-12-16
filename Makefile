SHELL := /usr/bin/env bash

.PHONY: fetch remaster verify shellcheck

fetch:
	./scripts/fetch-source-iso.sh

remaster: fetch
	./scripts/remaster.sh

verify:
	./scripts/verify-artifact.sh

shellcheck:
	shellcheck scripts/*.sh tests/*.sh
