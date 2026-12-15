#!/bin/bash
# Install the mounted CANN Toolkit and 910B operators as root.
set -eo pipefail

# A failed vendor installer retains its original exit status and logs.
trap 'status=$?; for log in /var/log/ascend_seclog/*.log; do
    if [ -f "$log" ]; then printf "\n%s\n" "$log"; tail -n 35 -- "$log" || :; fi
done; exit "$status"' ERR

export HOME=/root PATH="/opt/cann-python/bin:$PATH"
cd /root
umask 022
install -d -o root -g root -m 0755 /usr/local /usr/local/Ascend
bash /installers/toolkit.run --quiet --install --install-for-all --install-path=/usr/local/Ascend
# shellcheck disable=SC1091
source /usr/local/Ascend/cann/set_env.sh
bash /installers/910b-ops.run --quiet --install --install-for-all --install-path=/usr/local/Ascend
test -r /usr/local/Ascend/cann/include/acl/acl.h
bash /installers/nnal.run --quiet --install --install-for-all --install-path=/usr/local/Ascend
test -r /usr/local/Ascend/cann/lib64/libascendcl.so
