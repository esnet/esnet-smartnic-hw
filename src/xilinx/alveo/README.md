# Common Alveo shell

`xilinx_alveo_shell` provides the top-level register decoder, DMA streaming
path, PCIe VPD service and JTAG reset/readiness control shared by Alveo
platforms.

## VPD

`xilinx.alveo.vpd.rtl` contains the VPD service and its image builder.
`xilinx_alveo_vpd` integrates the image builder, PCIe configuration bridge,
software register block, AXI-Lite clock crossing and registered readiness
output. Product/application identity and build metadata are supplied as
parameters. Per-function configuration registers are independent; all
supported PFs read the same image.

The Alveo shell decoder connects its dedicated `vpd_axil_if` to this service.
Initialization clock/reset and card information are supplied separately;
initialization status and mask signals remain internal to the VPD block.

VPD runs from the free-running 100 MHz system clock on both US+ and Versal.
The common shell generates a registered startup reset. The VPD service
registers initialization readiness in the same domain. PCIe reset flushes
configuration transactions but does not rebuild the image or restart
card-info acquisition.

The architecture shell normalizes PCIe resets into the 100 MHz domain before
passing them to the common shell. Versal shares one endpoint-reset release
between VPD configuration access and JTAG reset control. US+ normalizes PERST#
and the QDMA user reset separately. DMA datapaths retain their DMA-domain reset.

`NUM_PHYS_FUNC`, `VPD_CLK_FREQ_HZ` (`CLK_FREQ_HZ` on `xilinx_alveo_vpd`) and
`CARD_INFO_EN` remain module parameters. The Alveo layers supply the frequency
from `xilinx_alveo_pkg` and the function count/provider enablement from their
architecture packages. Both architectures enable two physical functions.

The architecture supplies `xilinx_alveo_cardinfo_intf` in its provider clock domain.
`xilinx_alveo_cardinfo_intf_cdc` transfers coherent cache status and byte reads into
the 100 MHz VPD domain. US+ supplies cached CMS identity and static card
attributes at 50 MHz. Versal supplies an RPU-published card-info cache at
100 MHz. Providers own acquisition timeouts, cleanup and resource release;
the VPD watchdog selects static fallback independently if a provider does
not respond. There is no consumer cancellation signal.

## Registers

The Alveo VPD register block occupies BAR2 + `0x1000` on both architectures:

| Offset | Register | Contents |
|--------|----------|----------|
| `0x1000` | `control` | Bit 0 masks completion and selects static VPD reads |
| `0x1004` | `status` | Completion, error, early read, elapsed milliseconds and timeout |
| `0x1008` | `card_info` | Provider valid/error and nine-bit cache length |

AXI-Lite accesses cross into the VPD clock domain. Host reset clears software
control registers independently of VPD initialization. Readiness is asserted
on initialization completion or error. Provider errors and the six-second
watchdog select static fallback without card-specific records.

## VPD image construction

`xilinx_alveo_vpd_image` serves a shared, read-only image through `pci_vpd_intf` in
that interface's clock domain. The image contains the product ID resource,
static application/build records (`VA`, `VB`, `VR`, `VH`, `VT`), optional
card-specific records, checksum (`RV`) and end tag. Application/build metadata
and the product ID are supplied through parameters. Card-specific records
include flash/CMS register offsets (`VF`, `VC`), card name (`PN`), serial number
(`SN`) and controller version (`RM`).
External writes are ignored; out-of-range byte reads return `0xff`.

The product ID and textual keyword values are length-delimited, without an
appended NUL terminator. Static text uses its parameter-derived byte length.
For card-specific records the formatter inspects the value from the end and
excludes all trailing NULs before checking output capacity and writing its
length and bytes. The source TLV length and offsets are unchanged. Values
without a trailing NUL are copied in full; internal NULs, spaces and other
non-NUL bytes are preserved. An all-NUL value emits a zero-length keyword.
Checksum (`RV`) padding remains binary zero-filled data.

`CLK_FREQ_HZ` must match the interface clock and be a positive multiple of
1000 Hz (default 50 MHz). Both elapsed initialization time and the watchdog
use this frequency in synthesis and simulation.

With `CARD_INFO_EN=1` (the default), initialization consumes the card-info
TLV stream over `xilinx_alveo_cardinfo_intf`. The card-info and VPD interfaces
share a clock. The explicit `srst` input controls image initialization.
`card_info_if.vld` indicates that the length and buffer are available. Each
`card_info_if.rd` requests one byte and requires a `card_info_if.rd_vld`
response. A valid static image is available while fetching or parsing the
buffer. Successful construction publishes the completed image and asserts
`init_done`.

The card-info length and byte address are nine bits, supporting up to 511
input bytes. Each TLV has an eight-bit key, eight-bit value length and value
bytes. Supported keys are `0x27` (card name), `0x21` (serial number), `0x28`
(controller version), `0xf0` (flash register offset) and `0xf1` (CMS register
offset). Offset values contain the complete null-terminated text for `VF`
and `VC`, including the label and hexadecimal offset. Missing keys are
omitted. The completed image reserves 256 bytes for card records, checksum,
padding and end tag; records exceeding that capacity select static fallback.

The static image contains no card-specific records, including `VF`/`VC`.
This applies during acquisition, in static-only mode, on initialization
failure and when diagnostic masking selects the static image.

`card_info_if.error`, malformed/oversized data, or expiry of
`CARD_INFO_TIMEOUT_MS` terminates initialization with `init_error` and retains
the static image. The watchdog bounds the complete initialization, including
missing byte responses, and also asserts sticky `init_timeout` on expiry.
The default is 6000 ms; supported values are 1 through 16383 ms. Completion
and error are terminal until `srst`, so late provider results cannot replace
the selected image. A host reading across successful initialization should
wait for readiness first or retry if its checksum check fails, since the
static-to-complete transition can occur between byte accesses.

Set `CARD_INFO_EN=0` for static-only operation, including a shell without a
board-identity provider. Initialization completes with `init_done`; provider
inputs are ignored and no card-info requests are issued. Tie the unused
provider inputs low. `init_done_mask` masks completion and forces static
reads after dynamic initialization. It does not restart initialization.
`init_early_read` records reads before initialization reaches a terminal state.

## Verification

The VPD initializer suite checks the image builder directly. The static VPD
suite checks metadata, checksum, per-PF registers, unsupported functions,
AXI-Lite controls and PCIe reset through the VPD service. Set `NUM_FUNCS`
to `1`, `2` or `4` to exercise function-count parameterization.

```sh
make -C src/xilinx/alveo/vpd/tests/xilinx_alveo_vpd_init
make -C src/xilinx/alveo/vpd/tests/xilinx_alveo_vpd_static
```

The Alveo card-info transport has a standalone CDC test and OOC build.

```sh
make -C src/xilinx/alveo/tests/xilinx_alveo_cardinfo_intf_cdc
make -C src/xilinx/alveo/build/xilinx_alveo_cardinfo_intf_cdc
```

The Versal adapter suite checks the VPD registers through the PCIe AXI adapter,
top-level decoder and register clock crossing.
The US+ management suite covers CMS acquisition, cross-clock cache reads,
fallback and host access. `build/xilinx_alveo_vpd` provides an out-of-context
synthesis build with independent 100 MHz VPD and 250 MHz configuration clocks.
It includes JTAG reset control and checks that sharing the normalized reset
introduces neither combinational CDC nor duplicate-reset synchronization.
