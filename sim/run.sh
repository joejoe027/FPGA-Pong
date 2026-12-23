#!/bin/sh
# Run both testbenches with GHDL:  sh sim/run.sh
cd "$(dirname "$0")" || exit 1
rm -rf build; mkdir -p build/vga build/game
status=0

sed 's/mechanics_rate : INTEGER := 150000;/mechanics_rate : INTEGER := 4;/' \
    ../hdl/vga_controller.vhd > build/game/vga_controller.vhd

for t in game vga; do
    src=../hdl/vga_controller.vhd
    [ $t = game ] && src=build/game/vga_controller.vhd
    echo "== ${t}_tb =="
    FLAGS="--std=08 --workdir=build/$t"
    ghdl -a $FLAGS chipscope_stubs.vhd $src ${t}_tb.vhd || exit 1
    ghdl --elab-run $FLAGS ${t}_tb --ieee-asserts=disable-at-0 || status=1
done
exit $status
