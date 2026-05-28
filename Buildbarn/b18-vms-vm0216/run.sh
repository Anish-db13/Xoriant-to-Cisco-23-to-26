#!/usr/bin/env bash
set -eu

worker_hardlinking_fxos="worker-hardlinking-fxos"

#sudo -v
SUDO=''

setup () {
    local -
    set -x

    mkdir -p volumes

    mkdir -m 0777 -p "volumes/${worker_hardlinking_fxos}" "volumes/${worker_hardlinking_fxos}"/{build,cas,cas/persistent_state}
    mkdir -m 0700 -p "volumes/${worker_hardlinking_fxos}/cache"

    mkdir -p volumes/storage-{ac,cas}-{0,1}/persistent_state
    chmod 0700 volumes/storage-{ac,cas}-{0,1}/{,persistent_state}
}

cleanup() {
    EXIT_STATUS=$?
    local -
    set -x

    exit "$EXIT_STATUS"
}

setup
sudo ./docker-compose up -d "$@"
