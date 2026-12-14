#!/bin/bash
# Keep the CANN compiler's dependencies and linker stubs local to ATC.
set -eo pipefail
unset PYTHONHOME PYTHONPATH
export PATH="/opt/cann-python/bin:$PATH"
# shellcheck disable=SC1091
source /usr/local/Ascend/cann/set_env.sh
export LD_LIBRARY_PATH="$ASCEND_HOME_PATH/aarch64-linux/devlib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export PYTHONPATH="${PYTHONPATH:+$PYTHONPATH:}/opt/cann-python/lib/python3.11/site-packages"
exec "$ASCEND_HOME_PATH/bin/atc" "$@"
