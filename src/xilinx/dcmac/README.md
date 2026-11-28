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

Each core-reset path synchronizes the GT reset-done indication and then uses
`util_reset_stretch` to extend assertion by at least 19 complete core-clock
periods. At 781.25 MHz this supplies at least 24.32 ns, covering both duration
limits. Assertion remains asynchronous, a new request restarts the hold interval,
and a stopped core clock prevents reset release. The hold count is tied to the
core-clock frequency configured in `xilinx_dcmac_0_clk_wiz_0.tcl`.

[`xilinx_dcmac_0.reset.xdc`](ip/xilinx_dcmac_0.reset.xdc) applies the core-reset
false paths supplied by the IP using primitive type and pin names. It selects
only `RX_CORE_RESET` and `TX_CORE_RESET` on `DCMAC` primitives, independently of
generated wrapper hierarchy names. Other primitive pins and the external
reset synchronizer stages retain their timing checks.

The native Versal flow loads this XDC during implementation and tracks it as
a link-stage dependency. Changing the constraint causes implementation to
restart from linking without repeating shell synthesis.
