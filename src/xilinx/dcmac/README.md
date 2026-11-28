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
