#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: 2026 The Linux Foundation
#
# Holds the action to its Maven distribution cache: what Setup Maven
# installs into the tool cache, the action saves, and a later job
# restores without downloading Maven again.
#
# mark runs before the action. It records the job's start and requires
# a clean tool cache: no Maven CACHE_TEST_MAVEN on PATH, which would
# skip the install, and no tool-cache entry for it yet.
#
# check-installed runs after the action and requires mvn on PATH to be
# CACHE_TEST_MAVEN from the tool cache, beside the <arch>.complete
# marker @actions/tool-cache writes, which the cache entry must carry.
#
# check-restored also requires that marker to predate the job: Setup
# Maven writes a new one whenever it downloads, while a restore from
# the cache brings back the one written when the entry was saved.
#
# Usage:
#   maven-dist-cache.sh mark|check-installed|check-restored
#
# Reads CACHE_TEST_MAVEN, RUNNER_ARCH, RUNNER_TEMP and RUNNER_TOOL_CACHE.

set -euo pipefail

MODE="${1:?mode: mark, check-installed or check-restored}"
VERSION="${CACHE_TEST_MAVEN:?CACHE_TEST_MAVEN is not set}"
START="${RUNNER_TEMP:?}/maven-dist-cache.start"

# Node's os.arch(), which @actions/tool-cache names the directory by
case "${RUNNER_ARCH:-}" in
  X64) arch=x64 ;;
  ARM64) arch=arm64 ;;
  X86) arch=ia32 ;;
  ARM) arch=arm ;;
  *) echo "::error::Unknown runner arch '${RUNNER_ARCH:-}'"; exit 1 ;;
esac
entry="${RUNNER_TOOL_CACHE:?}/maven/${VERSION}"
home="${entry}/${arch}"
complete="${entry}/${arch}.complete"

case "${MODE}" in
  mark)
    if command -v mvn > /dev/null \
      && mvn --version | grep -qF "Apache Maven ${VERSION} ("; then
      echo "::error::Maven ${VERSION} is already on PATH; pick another"
      exit 1
    fi
    if [ -e "${entry}" ]; then
      echo "::error::${entry} exists before the action ran"
      exit 1
    fi
    : > "${START}"
    ;;
  check-installed | check-restored)
    status=0
    mvn_path="$(command -v mvn || true)"
    if [ -z "${mvn_path}" ] \
      || [ "$(realpath "${mvn_path}")" != "$(realpath -m "${home}/bin/mvn")" ]; then
      echo "::error::mvn on PATH is '${mvn_path}', not ${home}/bin/mvn"
      status=1
    elif ! mvn --version | grep -qF "Apache Maven ${VERSION} ("; then
      echo "::error::mvn on PATH is not Maven ${VERSION}"
      status=1
    fi
    if [ ! -f "${complete}" ]; then
      echo "::error::${complete} is missing; the cache entry is unusable"
      exit 1
    fi
    if [ "${complete}" -nt "${START}" ]; then
      if [ "${MODE}" = check-restored ]; then
        echo "::error::Maven ${VERSION} was downloaded, not restored"
        status=1
      else
        echo "Cold cache: Setup Maven installed ${VERSION}; the action saved it"
      fi
    else
      echo "Maven ${VERSION} was restored from the cache"
    fi
    exit "${status}"
    ;;
  *)
    echo "::error::Unknown mode '${MODE}'"
    exit 1
    ;;
esac
