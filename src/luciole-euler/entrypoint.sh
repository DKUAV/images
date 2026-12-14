#!/bin/bash
# Apply the installed Toolkit paths to non-interactive commands as well.
set -e
# shellcheck disable=SC1091
source /etc/profile.d/ascend-dev.sh
exec /usr/local/bin/docker-entrypoint "$@"
