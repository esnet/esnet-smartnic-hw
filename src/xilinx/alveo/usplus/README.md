# UltraScale+ Alveo management

The PCIe endpoint provides two PFs and four VFs per PF, with SR-IOV,
mailbox, function-level reset and ACS enabled. Each PF has a 256 KiB DMA
BAR0 and an 8 MiB user BAR2; each VF has a 32 KiB DMA BAR0 and an 8 MiB
user BAR2. These BARs are 64-bit and non-prefetchable. Each function has
eight MSI-X vectors, and the DMA engine implements 512 queue sets shared
across functions. The wrapper acknowledges FLR notifications after four
DMA clocks and clears pending completions on DMA reset. Legacy configuration
access exposes a read-only VPD capability at configuration-space offset
`0xb0` on both PFs.

SYSMON uses the free-running 100 MHz board clock and its own library
AXI-Lite CDC from the 125 MHz register bus, including reset synchronization.
Its divide-by-20 setting produces a 5 MHz ADC clock. The register window
starts at BAR2 + `0x210000` and spans 8 KiB, matching the IP address width;
addresses above this window are not forwarded to SYSMON. Only on-chip
sensors are enabled; the wrapper has no external VP/VN analog inputs.

`xilinx_alveo_usplus_cms` connects the board-specific CMS Subsystem 4.0 IP,
`xilinx_usplus_cms_subsystem`, to a 32-bit AXI-Lite interface and the card's
satellite UART/GPIO. The IP selects its bundled MicroBlaze firmware from
the target FPGA device: U55C, U280, or U200/U250.

The common US+ module shares a free-running 50 MHz clock between CMS and
QSPI. Each peripheral has its own library AXI-Lite CDC from the shell's
125 MHz register bus. The CMS interface presented to the board module is
already in the 50 MHz domain. CMS fetching and VPD construction use a startup
reset independent of PCIe. Once fetching finishes, host reset also resets
the CMS interface, while cached identity and VPD remain available. Host
software uses polling; the CMS watchdog interrupt is not routed to PCIe.

The CMS window starts at BAR2 + `0x240000` and spans 256 KiB. Initialization
starts the MicroBlaze, fetches card information, then holds the MicroBlaze
in reset and releases register access to the host. Software can restart it:


1. Write `1` to `MB_RESETN_REG`, CMS offset `0x20000` (BAR2 + `0x260000`).
2. Wait for `REG_MAP_ID_REG`, CMS offset `0x28000`, to become `0x74736574`.
3. Wait for bit 0 of `HOST_STATUS2_REG`, CMS offset `0x2830c`, to become `1`.

See [PG348: Register Space](https://docs.amd.com/r/en-US/pg348-cms-subsystem/Register-Space)
for the firmware register map.

## VPD and initialization status

`xilinx_alveo_usplus_vpd_cardinfo` combines static card attributes with the
dynamic CMS card-info cache and supplies the common `xilinx_alveo_vpd`
service. Static attributes include flash/CMS BAR2 offsets `0x220000` and
`0x240000`, encoded as null-terminated `VF`/`VC` values in the internal
card-info TLVs. The common VPD formatter removes trailing NULs from these and
the CMS-provided text when constructing host-visible, length-delimited records.
Dynamic attributes include the card name, serial number and controller version.
The provider retains the full 255-byte CMS cache; its combined stream uses nine-bit
lengths and addresses.

Product/application identity, build ID, Git repository/hash and build time
are supplied separately to the common VPD service as static metadata.
`xilinx_alveo_cardinfo_intf` carries the combined cache and provider reset in
the 50 MHz management domain. The common shell transfers cache status and
byte reads into its free-running 100 MHz VPD domain. Frequency, function
count and provider enablement remain explicit module parameters supplied
from the Alveo packages.

Initialization completes while PCIe reset is asserted. PCIe reset clears
pending configuration accesses without restarting card acquisition or
rebuilding VPD. The JTAG `ready` probe indicates completion or error.
On provider failure or expiry of the VPD watchdog, static VPD remains
readable without card-specific records, including flash/CMS offsets.

The CMS fetcher owns a 5.5-second acquisition deadline covering all states,
including stalled AXI channels. On expiry it resets the partial transaction
and downstream CMS interface, then releases CMS for host access. VPD does
not cancel acquisition.

[Common VPD registers](../README.md#registers) are at BAR2 + `0x1000`.
US+ system configuration exposes `card_info_status` at BAR2 + `0x20002c`:
provider valid, raw eight-bit CMS cache length, and card-length, AXI,
boot-timeout and acquisition-timeout errors. This status crosses into the
register domain as a coherent sampled bus.

Shell synthesis generates `shell_build_info.svh` from the build ID,
application name and Git identity. Identical build identity preserves the
header's timestamp and modification time. `BUILD_TIMESTAMP` can explicitly
select the timestamp; `SHELL_VPD_PRODUCT_ID`, `SHELL_VPD_APPLICATION_ID`,
`SHELL_VPD_BUILD_GIT_REPO` and `SHELL_VPD_BUILD_GIT_HASH` override identity
fields. Configured example builds supply their firmware-facing application
name automatically.

Run the management integration test with:

```sh
make -C src/xilinx/alveo/usplus/tests/xilinx_alveo_usplus_vpd
```

The CMS-backed PCI VPD tests exercise image construction and configuration-space
access, including byte enables, function isolation, burst writes, concurrent
reads, and reset recovery.

```sh
make -C src/xilinx/alveo/usplus/tests/xilinx_pci_vpd
make -C src/xilinx/alveo/usplus/tests/xilinx_pci_vpd_cfg_ext
```

Set `ONS_VPD=1` to select the ONS image builder and configuration-space bridge.

The provider test checks static offset formatting, the complete dynamic
cache, accesses crossing byte 255 and reset behavior:

```sh
make -C src/xilinx/alveo/usplus/tests/xilinx_alveo_usplus_vpd_cardinfo
```

U55C and U280 expose the CMS HBM-monitor inputs. These inputs are tied to
zero until HBM controllers supply temperature and trip information; leave
HBM temperature monitoring disabled in software. The external HBM_CATTRIP
output is driven low.

On U250, CMS owns the two QSFP management interfaces. Its native reset
defaults release module reset, disable low-power mode, and assert both
active-low module selects. Satellite GPIO and UART, and the U250 QSFP
inputs, use the native subsystem's input synchronization. The internal
`XILINX_USPLUS_CMS_QSFP_IO` build define selects the U250 port binding;
the RTL component has no configuration parameters.

The IP simulation build exports a flattened functional model from the
synthesized checkpoint, including the firmware-initialized memories.
This avoids dependencies on generated block-design names and tests the
native hardware without the card-information fetch FSM or its model.

PCIe reset is buffered by the board wrappers, which also constrain its
package pin. QDMA therefore uses a custom reset board interface and receives
the buffered logic signal.

## AXI-Lite ILA CDC waivers

[The ILA waiver file](ip/xilinx_alveo_usplus_axil_ila.waivers.xdc) is
registered through `VALIDATION_WAIVER_REFS` in
`scripts/Makefiles/shell_proj_config.mk` for the
`xilinx_alveo_usplus_axil_ila` reference. Vivado applies
it relative to each instance, including references uniquified during
synthesis, without depending on shell hierarchy or instance names.

Its CDC-1 waivers cover three internal path families:

- Capture-control reset or trigger-memory configuration to counter enables.
- Arm handshake to advanced-trigger state enables.
- Trigger-memory configuration to advanced-trigger flags.

The generated vendor files `ila_v6_2/constraints/ila.xdc` and `ila_impl.xdc`
explicitly false-path these transfers. Reapplying the vendor implementation
constraints after optimization leaves the CDC-1 findings unchanged. The
additional validation waivers match these reviewed source/destination pin
families separately for each instance of this IP reference. Additional
CDC-6 waivers cover the vendor-excepted debug-data and capture-address
configuration buses, each with two destination synchronizer stages. These
waivers exclude probe inputs, paths crossing the IP boundary, other IP
references, and other CDC rules.

CDC-15 waivers additionally cover vendor-excepted trigger-memory state
data, counter-load configuration, arm-handshake resets and capture/trigger
state, sample-counter and comparator configuration, and status readback
into the XSDB registers.
The status families are captured-sample counts, advanced-trigger enable
and sequencer state, trigger flags, capture/trigger status, and latched
capture configuration. Each waiver pairs reviewed source and destination
families within one ILA instance. The generated `ila.xdc` and
`ila_impl.xdc` explicitly except these transfers; the paths remain reported
by `report_cdc` despite their active timing exceptions.

[The match-logic CDC-10 waiver](ip/ltlib_v1_0_3_all_typeA.waivers.xdc) is
registered separately for the vendor `ltlib_v1_0_3_all_typeA` reference.
Vivado scopes it to each individual component instance, including parameterized
and uniquified references. It covers the internal configuration transfer from
`u_srl_drive/CLK` to
`I_WHOLE_SLICE.G_SLICE_IDX*.U_ALL_SRL_SLICE/I_IS_TERMINATION_SLICE_W_OUTPUT_REG.DOUT_O_reg/D`.
Source and destination stay inside the same component, independently of its
generated match-unit index or position in the ILA hierarchy.

Vendor `ila.xdc` actively false-paths this configuration transfer. Its commented
CDC-10 waiver covers a nested calibration variant; its disabled status is not
treated as vendor approval. The additional waiver records acceptance of the
vendor-managed configuration path and is limited to CDC-10 and these internal
endpoints. Probe inputs, other endpoint families and crossings between
component instances remain checked.

These waivers load only when collecting validation reports. They add no
timing exceptions and do not change the saved checkpoint. Review the
waiver coverage when changing the ILA IP version or configuration; these
waivers accept vendor-managed CDC behavior and are not an independent proof
of CDC safety. Waived paths and unused waivers are retained in the native
validation reports.

## QDMA calibration CDC waiver

[The QDMA waiver file](ip/xilinx_alveo_usplus_qdma.waivers.xdc) is scoped to
the generated `xilinx_alveo_usplus_qdma` IP reference. It covers only the
CDC-15 transfer from `U_TXOUTCLK_FREQ_COUNTER/testclk_cnt_reg` to
`freq_cnt_o_reg` inside the PCIe GT Wizard's CPLL calibration logic.

In the reviewed QDMA 5.1 / GT Wizard 1.7.22 implementation, the counter
enable is synchronized into the measured-clock domain. The reference-domain
FSM stops the measurement, waits in `HOLD_STATE` until its hold count reaches
15, then captures the frequency result in `UPDATE_STATE`. The generated
`*_pcie4c_ip_gt.xdc` explicitly false-paths this held-result transfer. The
waiver excludes other GT controls, resets, QDMA queues, and packet data.
Review the protocol and generated exceptions again when changing IP version
or configuration.

## Debug-hub FIFO CDC waiver

[The debug-hub waiver file](ip/dbg_hub.waivers.xdc) is scoped to Vivado's
automatically inserted `dbg_hub` reference. The reviewed XSDB 3.0.5 hub
uses FIFO Generator 13.1.5 for its command read/write FIFOs. Their
dual-clock RAM payloads are protected by the vendor FIFO pointer protocol;
the affected RAM write-clock to output-register paths already have active
false-path exceptions in the checkpoint.

The CDC-15 waiver covers only the `U_CMD6_RD/U_RD_FIFO` and
`U_CMD6_WR/U_WR_FIFO` distributed RAM to `gpr1.dout_i_reg` transfers.
It excludes FIFO controls, other debug-hub logic, and application FIFOs.
The QDMA and debug-hub waivers are registered only for native UltraScale+
validation and, like the ILA waivers, do not change RTL or timing exceptions.
Reassess their endpoint coverage when changing Vivado or IP versions.
These waivers accept the vendor CDC contracts; they are not independent
proofs of the internal protocols.

## FIFO pointer CDC waivers

Native shell validation also registers the common library's
`src/sync/build/sync_ctr/waivers.xdc` for the `sync_ctr` reference. The FIFO
controllers increment their binary pointers by one per accepted operation;
`sync_ctr` registers their Gray encoding before the three-stage destination
synchronizer. The component-owned CDC-6 waiver covers only that transfer.
It does not waive arbitrary changing buses passing through `sync_meta`.
Source-period max-delay and minimum-clock-period bus-skew constraints still
bound the physical crossing. Both FIFO domains must be initialized before
use, and reset flushes the FIFO through its coordinated reset handling.

## CMAC license validation

The CMACs use CAUI4, with auto-negotiation/link training (AN/LT) and the AN/LT
TX trainer disabled. Generated CMAC checkpoints nevertheless list the
separately licensed `cmac_an_lt` feature as `design_linking`, causing Vivado
`12-1790` during bitstream generation. The base `cmac_usplus` feature has a
purchased license. [PG203 licensing guidance](https://docs.amd.com/r/en-US/pg203-cmac-usplus/Licensing-and-Ordering)
explicitly permits ignoring the AN/LT license warning when that feature
is not required.

The [UltraScale+ validation policy](../../../../cfg/validation/usplus.json)
waives only the complete warning listing both expected CMACs, with
`cmac_an_lt@2020.05` using `design_linking` and `cmac_usplus@2020.05` using
`bought` licenses. It accepts at most two copies: the image transcript and
the bitstream phase log. Other IP cores, license states, incomplete listings,
and log sources remain unwaived.

Before applying this exception, validation inspects `CORE_GENERATION_INFO`
in each generated CMAC checkpoint's Verilog stub. Both checkpoints must
confirm CAUI4 mode, disabled AN/LT and TX trainer, and the reviewed license
states. Missing or newer-than-route checkpoints, changed settings, and
unrecognized metadata fail validation. The shell adapter supplies these
inputs from the example's generated IP tree; configuration evidence and
checkpoint hashes are retained in the validation JSON. Revisit the policy
when changing CMAC configuration or licensing. This exception does not
suppress the original Vivado warning in build logs.
