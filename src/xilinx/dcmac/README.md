# DCMAC integration

`dcmac_wrapper` connects the DCMAC subsystem to the GT quads, reference clock,
clock wizard, reset synchronizers and AXI interfaces. `xilinx_dcmac_wrapper`
connects the generated DCMAC IP to those interfaces.

## Core-reset timing

DCMAC `RX_CORE_RESET` and `TX_CORE_RESET` are asynchronous hard-block inputs
with internal reset synchronization. PG369's
[reset requirements](https://docs.amd.com/r/3.0-English/pg369-dcmac/Resets)
require assertion for at least 24 ns or eight associated clock cycles and
stable clocks before release.

`xilinx_dcmac_core_reset` waits for both GT quads in each direction. The GT IP
uses master-reset mode, whose reset-done outputs are synchronous to the
free-running `init_clk`. Each combined condition passes through `sync_reset`,
which registers release in `init_clk` before retiming into `core_clk`. Reset
assertion remains asynchronous through both stages.

Each core-reset path then uses `util_reset_stretch` to extend assertion by at
least 19 complete core-clock periods. At 781.25 MHz this supplies at least 24.32 ns, covering both duration
limits. A new request restarts the hold interval, and a stopped core clock
prevents reset release. The hold count is tied to the
core-clock frequency configured in `xilinx_dcmac_0_clk_wiz_0.tcl`.

[`xilinx_dcmac_0.reset.xdc`](ip/xilinx_dcmac_0.reset.xdc) applies the core-reset
false paths supplied by the IP using primitive type and pin names. It selects
only `RX_CORE_RESET` and `TX_CORE_RESET` on `DCMAC` primitives, independently of
generated wrapper hierarchy names. Other primitive pins and the external
reset synchronizer stages retain their timing checks.

The native Versal flow loads this XDC during implementation and tracks it as
a link-stage dependency. Changing the constraint causes implementation to
restart from linking without repeating shell synthesis.

## GT clock-buffer clear coverage

Each RX/TX `MBUFG_GT` takes `CLR` and `CLRB_LEAF` from the GT wizard's
reset controller. The generated controller runs on the free-running 100 MHz
clock, releases `CLRB_LEAF` first, and waits another 16 cycles before releasing
`CLR`. In the implemented design each `CLR` is driven through a dedicated
`BUFG_GT_SYNC` inside the GT IP.

AMD's [clock-buffer documentation](https://docs.amd.com/r/en-US/am003-versal-clocking-resources/BUFG_GT-and-BUFG_GT_SYNC)
specifies asynchronous clear assertion and synchronized release, with no
setup/hold timing arc on `CLR`. Vivado reports the four `MBUFG_GT/CLR` pins
under `check_timing`'s `pulse_width_clock` category because they have only
pulse-width checks. These controls are reset signals, rather than periodic
clocks; that coverage finding does not report a measured pulse-width failure.
See the [check definition](https://docs.amd.com/r/2025.2-English/ug906-vivado-design-analysis/Check-Timing-Section).

The V80 validation configuration accepts only the complete four-pin coverage
section for RX/TX in `g_gt[0]` and `g_gt[1]` under `dcmac_wrapper_0`. Changed
pin names, additional pins, or changed counts remain visible. The exception
changes no timing constraints: measured pulse-width failures, other clock
coverage findings, and CDC violations retain their checks.

## Reset-controller verification

The focused `xilinx_dcmac_core_reset` simulation checks independent RX/TX
operation, both-quads-ready gating, source- and destination-clock stalls,
asynchronous assertion with both clocks stopped, short requests from each quad,
and reassertion during the hold interval. Release monitors check at least 24 ns
and 19 core-clock edges on every observed reset pulse.

The OOC build uses 100 MHz `init_clk` and 781.25 MHz `core_clk`. Its post-build
check requires the controller's CDC paths to have no critical findings and
verifies both source-domain qualifiers and all destination reset-retiming
stages survive optimization. A separate combinational reset crossing acts as
a negative control and must produce CDC-10. No CDC waivers are applied by this
check.

```sh
make -C src/xilinx/dcmac/tests/xilinx_dcmac_core_reset
make -C src/xilinx/dcmac/tests/xilinx_dcmac_core_reset SIM=verilator
make -C src/xilinx/dcmac/build/xilinx_dcmac_core_reset
```
