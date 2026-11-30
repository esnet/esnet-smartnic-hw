# Xilinx PCIe support

`xilinx_pci_cfg_ext_vpd` implements the VPD capability at configuration-space
byte offset `0xb0`, with independent address, flag and data registers for each
physical function. `CFG_EXT_NXT_CAP` supplies the next capability pointer.
Unsupported function numbers read as zero and writes are ignored. The PCIe IP
must be configured to route the legacy configuration window to this component;
the bridge does not enable the capability in the IP configuration itself.

The configuration side uses `xilinx_pci_cfg_ext_intf`. The caller supplies its
configuration reset as active-high `vpd_cfg_srst`, normalized into the
`pci_vpd_intf` clock domain. The byte-wide storage side uses `pci_vpd_intf`
and active-high `vpd_srst` in that same domain.
Requests are arbitrated between physical functions and cross clock domains
through common-library asynchronous FIFOs. The storage peripheral must return
one `rd_vld` response per byte read. Writes have no storage response; persistence
and write protection are properties of the storage peripheral.

Either reset flushes both FIFOs and resets the configuration state, with reset
deassertion synchronized in each domain. Reset aborts in-flight operations;
the controller must restart them after reset. Storage initialization is managed
separately by the storage peripheral.

Run the integration tests with:

```sh
make -C src/xilinx/pci/tests/xilinx_pci_vpd_cfg_ext
```

Run the same tests against the ONS bridge with:

```sh
make -C src/xilinx/pci/tests/xilinx_pci_vpd_cfg_ext ONS_VPD=1
```

The default tests use `xilinx_pci_vpd` and the CMS model. `ONS_VPD=1` selects
both the ONS bridge and image builder, using the CMS fetch component and model
as the card-info fixture. Both image builders emit length-delimited text.
The suites exercise byte enables,
function isolation, unsupported functions, burst writes, concurrent reads
and reset recovery.

## VPD image construction

`xilinx_pci_vpd` serves a shared, read-only image through `pci_vpd_intf` in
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
TLV stream described below. `card_info_vld` indicates that the supplied length
and buffer are available; each `card_info_rd` requests one byte and requires a
`card_info_rd_vld` response. A valid static image is available while fetching
or parsing that buffer. Successful construction publishes the completed image
and asserts `init_done`.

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

`card_info_error`, malformed/oversized data, or expiry of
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

Run the image and initialization suites with:

```sh
make -C src/xilinx/pci/tests/xilinx_pci_vpd
make -C src/xilinx/pci/tests/xilinx_pci_vpd_init
```

The independent ONS image builder has direct cache/formatter tests for source
TLV preservation, trailing-NUL removal, empty values, delayed responses,
checksums, static fallback and its 128-byte output-capacity boundary:

```sh
make -C src/xilinx/pci/ons/tests/system_config_vpd
make -C src/xilinx/pci/ons/build/system_config_vpd
```
