#!/usr/bin/env bash
set -eo pipefail
profile=${1:?library, dsp or full}
source_dir=${2:-.}
build_dir=${3:-build}
stage=${4:-"$PWD/stage"}
source "${SDK_ENV:?path to the Yocto SDK environment-setup script}"
set -u
dsp=ON
edge=OFF
case "$profile" in
    library) dsp=OFF ;;
    dsp) ;;
    full) edge=ON ;;
    *) exit 2 ;;
esac
cmake -S "$source_dir" -B "$build_dir" -DCMAKE_BUILD_TYPE=RelWithDebInfo \
    -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
    -DBUILD_AUDIO_OFFLOAD_EXAMPLE="$dsp" -DBUILD_2DFFT_OFFLOAD_EXAMPLE="$dsp" \
    -DBUILD_SIGNAL_CHAIN_BIQUAD_EXAMPLE="$dsp" -DBUILD_EDGE_AI_EXAMPLE="$edge" \
    -DTVM_ROOT="${TVM_ROOT:-}" -DTVM_RUNTIME_LIB="${TVM_RUNTIME_LIB:-}"
cmake --build "$build_dir" --parallel 2
DESTDIR="$stage" cmake --install "$build_dir"
lib="$stage/usr/lib/libti_rpmsg_dma.so"
readelf -h "$lib" | grep 'Machine:.*AArch64'
test -L "$lib"
for header in "$source_dir"/library/include/*.h; do
    cmp "$header" "$stage/usr/include/$(basename "$header")"
done
cat > "$build_dir/consumer.c" <<'C'
#include <rpmsg.h>
int main(void) { return init_rpmsg(0, 0); }
C
# Yocto CC contains the compiler and target flags.
$CC "$build_dir/consumer.c" -I"$stage/usr/include" -L"$stage/usr/lib" -lti_rpmsg_dma -o "$build_dir/consumer"
if [[ "$dsp" == ON ]]; then
    for app in rpmsg_2dfft_example rpmsg_audio_offload_example rpmsg_sigchain_biquad_example; do
        test -x "$stage/usr/bin/$app"
    done
    test -s "$stage/usr/share/2dfft_test_data/2dfft_expected_output_data.bin"
    test -s "$stage/etc/dsp_offload.cfg"
    for fw in "$source_dir"/example/{2dfft,audio_offload,sigchain_biquad}/firmware/*.out; do
        test -s "$stage/usr/lib/firmware/$(basename "$fw")"
    done
fi
if [[ "$edge" == ON ]]; then
    test -x "$stage/usr/bin/rpmsg_inference_example"
    test -x "$stage/usr/bin/tvm_model_daemon"
    for config in "$source_dir"/example/edge-ai/json_files/*.json; do
        cmp "$config" "$stage/usr/share/tvm_inference/json/$(basename "$config")"
    done
    for unit in tvm-model-daemon tvm-model-preload; do
        test -n "$(find "$stage" -name "$unit.service" -print -quit)"
    done
fi
