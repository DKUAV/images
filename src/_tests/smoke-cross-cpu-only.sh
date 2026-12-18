#!/bin/bash
# Check the published CPU variant before adding the optional CANN layer.

header "CPU variant isolation"
assert_cmd "CANN and ATC are absent" bash -c \
    'test ! -e /usr/local/Ascend/cann && test ! -e /opt/cann-python && ! command -v atc'
for root in /opt/cross/sysroots/*-aarch64; do
    assert_cmd "$root excludes AscendCL" test ! -e "$root/usr/local/Ascend"
done
smoke_summary
