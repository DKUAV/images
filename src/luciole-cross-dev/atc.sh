#!/bin/bash
# Select the vendor environment only for ATC and its child processes.
set -eo pipefail
unset PYTHONHOME PYTHONPATH
python_prefix=$(/opt/cann-python/bin/python3 -I -c 'import sys; print(sys.base_prefix)')
python_site=$(/opt/cann-python/bin/python3 -I -c 'import sysconfig; print(sysconfig.get_path("purelib"))')
export PATH="/opt/cann-python/bin:$python_prefix/bin:$PATH"
# shellcheck disable=SC1091
source /usr/local/Ascend/cann/set_env.sh
export LD_LIBRARY_PATH="/usr/local/Ascend/cann/x86_64-linux/devlib:$python_prefix/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"
export PYTHONPATH="${PYTHONPATH:+$PYTHONPATH:}$python_site"
vendor_atc=$(type -P atc)
if [ "$vendor_atc" = /usr/local/bin/atc ]; then
    echo 'CANN 8.5.0 did not put its ATC executable on PATH' >&2
    exit 127
fi
exec "$vendor_atc" "$@"
