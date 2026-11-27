# AVED block design integration

`xilinx_aved.tcl` imports and configures the AVED block design for the native
Versal shell, including the CPM5 PCIe application endpoint.

## Application PCIe endpoint

PCIE0 provides two PFs with four VFs each. SR-IOV, mailbox, FLR and ACS are
enabled, with eight MSI-X vectors per PF and VF. PF DMA BAR0 is 512 KiB;
VF DMA BAR0 is 32 KiB. CPM5 places the PF MSI-X table at BAR0 + `0x50000`,
inside its larger PF aperture. PF and VF user BAR2 windows are 8 MiB, translated
to NoC address `0x0000020300000000`. Both BARs are 64-bit and
non-prefetchable. CPM5 retains its 4096 queue sets; the application-facing
shell interface uses the common 512-queue contract.

VF BARs must use the `BAR<n>_SRIOV_QDMA_*` settings. In QDMA mode, CIPS
derives the generic `SRIOV_BAR<n>_*` settings from those values, overwriting
direct assignments to the generic fields. The BD script checks every
requested application PCIe setting against `CPM_CONFIG_INTERNAL` after
validation and fails if a setting is missing or changed. PF0 QDMA BAR
attributes are copied to PF1, while each PF's VF count is set explicitly.

The original AVED management endpoint remains on PCIE1 with its own BAR
layout. Its configuration is retained when overlaying the PCIE0 settings.
The PCIE0 legacy configuration extension exports the `0xb0`–`0xbf` window
for the VPD capability on PF0 and PF1. The AVED adapter converts the CPM5
16-bit function number to the shared configuration interface, rejecting
unsupported function numbers without aliasing the supported PFs.

## RPU card-info publication

The RPU's `cips/M_AXI_LPD` path reaches a dedicated AXI-Lite master boundary,
`m_axi_card_info`, through `base_logic/rpu_sc/M02_AXI`. It uses the existing
100 MHz PL clock and peripheral reset, exported as `clk_pl0_100mhz` and
`rstn_pl0_100mhz`. The external bus has 32-bit address/data channels; `xilinx_aved_adapter`
selects the low 12 address bits for the local cache registers.

| RPU address window | Target |
|--------------------|--------|
| `0x80010000`–`0x80010fff` | Existing GCQ RPU interface |
| `0x80044000`–`0x80044fff` | Existing SMBus controller |
| `0x80045000`–`0x80045fff` | Card-info publication cache |

The exported hardware handoff generates `XPAR_M_AXI_CARD_INFO_BASEADDR`
(`0x80045000`) and `XPAR_M_AXI_CARD_INFO_HIGHADDR` (`0x80045fff`) in the R5
BSP's `xparameters.h`.

The publication window is separate from the PCIe endpoint maps and AMI's
management queue. The overlay extends the existing interconnect without
modifying the AVED source design. The cache's register layout and reset
contract are documented in the [RTL README](../rtl/README.md).

## CPM5 dedicated GT coverage waiver

The V80 [validation policy](../../../../../cfg/validation/av80.json) accepts
one specific `unconstrained_internal_endpoints` section from `check_timing`:
112 GTYP control pins reported under constant clocks, with zero ordinary
unconstrained maximum-delay endpoints. The scope is seven pin families on
four channels in each of the four quads under
`top_i/cips/inst/cpm_0/inst/gt_quad_inst[0-3]/inst/quad_inst`:

- `CH[0-3]_PHYESMADAPTSAVE`
- `CH[0-3]_RXDLYALIGNREQ`
- `CH[0-3]_RXMLDCHAINDONE`
- `CH[0-3]_RXMLDCHAINREQ`
- `CH[0-3]_RXPHALIGNREQ`
- `CH[0-3]_RXPHSETINITREQ`
- `CH[0-3]_RXPHSHIFT180`

These are direct connections from the CPM hard primitive, not tied-off
signals or application RTL. AMD documents that the four CPM5 GTYP quads
have [dedicated connectivity](https://docs.amd.com/r/en-US/pg346-cpm-pcie/GT-Selection-and-Pin-Planning-for-CPM5)
and cannot be bypassed to programmable logic. The generated CPM5 vendor
constraints, `ip_cpm5.xdc`, explicitly apply `set_case_analysis 0` to
`gt_quad_inst?/inst/quad_inst/CH?_?XUSRCLK` (and the latency clocks).

In the reviewed Vivado 2025.1 routed netlist, all 112 endpoints are driven
by `CPM_INST`: 16 have setup/hold checks against `TXUSRCLK`, and 96 against
`RXUSRCLK`. All 224 checks are already disabled by the vendor constant-clock
analysis. Reasserting the vendor clock case analysis leaves the coverage
finding and routed timing unchanged. The exception accepts reporting of
these dedicated hard-block connections; it does not establish that the
signals are inactive in hardware.

The JSON waiver changes validation accounting only. It adds no clocks,
case analysis, false paths, or timing-arc disables. It requires the complete
112-entry constant-clock section, the reviewed hierarchy/pin families,
and zero ordinary unconstrained endpoints. Additional endpoints, different
pin families, other GT instances, and ordinary unconstrained paths remain
unwaived, as do the separate DCMAC clock-coverage findings.

Revisit this exception when updating the CIPS/CPM IP, the CPM GT topology,
or the vendor timing constraints. The rationale relies on AMD's dedicated
CPM-to-GT integration contract; it is not an independent hardware timing
proof. Full original coverage reports remain available in validation outputs.

## DDR4 clock ownership during BD synthesis

Each DDR4 controller's generated `*_ip.xdc` defines its 200 MHz input clock.
Vivado 2025.1 also emits the same input clocks in `xilinx_aved_ooc.xdc`,
producing `Constraints 18-1056` in standalone BD synthesis. The duplication
also occurs with Vivado's native `create_ip_run` OOC flow, without the
library's manual synthesis-run setup or automatic reference constraints.

The component registers `xilinx_aved.synth.setup.tcl` using the library's
optional `BD_SYNTH_SETUP_TCL` setting. The manager sources it in the BD
project after generating products and before launching synthesis. This is
a project-configuration step: Vivado's run `TCL.PRE` hook is too early,
before the run has added its source files.

The setup checks that both DDR4 IP XDCs are enabled for synthesis and define
the same periods as the two generated boundary defaults. It writes a local
filtered OOC XDC omitting only those two defaults, disables the original BD
OOC file, and registers the filtered file for OOC processing with the same
processing order. Every other generated line, including the HBM and PCIe
clock definitions, is retained. Vendor files and DDR4 IP constraints are
not modified. Unrecognized or missing clock definitions fail the setup.

The setup is idempotent, so repeating an unchanged preparation does not
rewrite its output. Its source timestamp is a synthesis dependency.
Like other project configuration, file-property changes persist in the
managed BD project; explicitly undo them or recreate that project if the
setup is removed. This configuration does not change how the parent shell
imports the BD or its IP constraints.

The CI IP-preparation job still explicitly refreshes the BD for each build
ID. `BUILD_ID` is exported as `BITSTREAM_USERID`, and `xilinx_aved.tcl` embeds
it as CIPS `JTAG_USERCODE`. A different ID changes the BD and requires fresh
synthesis. The unchanged-output checks apply only when the generated BD
and its synthesis setup are unchanged; they do not permit reuse across
JTAG USERCODE changes.

## Armed hot-reset GPIO CDC waiver

AVED forms the full-PDI hot-reset request as the AXI GPIO channel-1 arm bit
AND the inverted DMA AXI reset status. The combinational result feeds both
channel-2 GPIO input readback and `PMCPLIRQ[4]`; `place.pre.tcl` connects the
PMC interrupt tap. The GPIO input already uses the vendor's synchronizer.

AMI arms the GPIO, removes the device, waits 1 ms, and then asserts secondary
bus reset. The driver clears the arm bit during PCIe configuration. This is a
software-armed control-level transfer: the arm bit must be stable before the
requested hot reset. Arbitrary arm changes concurrent with DMA reset are outside
that protocol. The shared interrupt tap makes changes to this logic affect
full-PDI reload behavior as well as GPIO readback.

[`xilinx_aved.waivers.xdc`](xilinx_aved.waivers.xdc) accepts only CDC-10 from the
reviewed QDMA reset-status source register to bit 0 of this GPIO's first input
synchronizer stage. It is loaded relative to each `xilinx_aved` instance by
native Versal validation. Other GPIO inputs, other CDC rules and other source
registers remain subject to validation. The waiver changes reporting only;
the gate, synchronizer, PMC interrupt connection and timing constraints retain
their existing behavior. Changes to the arm protocol or vendor hierarchy require
review of this exception.
