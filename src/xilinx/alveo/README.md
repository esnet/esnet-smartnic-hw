# Common Alveo shell

`xilinx_alveo_shell` provides the top-level register decoder, DMA streaming
path, PCIe VPD service and JTAG reset/readiness control shared by Alveo
platforms.

## VPD

See the architecture diagrams for [UltraScale+](usplus/docs/vpd.md)
and [Versal](versal/docs/vpd.md).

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

The architecture supplies `xilinx_alveo_cardinfo_intf` in its provider clock
domain. UltraScale+ acquires CMS identity at 50 MHz and adds the flash and
CMS offsets. Versal serves the cache published by the RPU at 100 MHz.
`xilinx_alveo_cardinfo_intf_cdc` transfers field requests, replies and
coherent publication status into the VPD clock domain. It buffers one
complete reply so providers can send consecutive valid bytes at their
own clock rate. Providers own acquisition timeouts and resource cleanup.
The VPD watchdog bounds the complete image build.

## Card-info field interface

Each provider indexes its private TLV snapshot with
`xilinx_alveo_cardinfo_lookup`. The lookup indexes the first occurrence
of each recognized field, skips unknown keys, and checks every record
boundary before replying. A truncated header or value anywhere in the
snapshot produces an error.

The provider holds a published snapshot or an acquisition error until
reset. After `published` asserts, the image builder pulses `req` with a
field code and waits for `rsp_valid`. A `FIELD_FOUND` reply provides the
length and then sends exactly that many bytes, in order, on cycles with
`data_valid`. The consumer accepts every valid byte and issues its next
request after the reply completes. A zero-length found field,
`FIELD_ABSENT` and `FIELD_ERROR` finish with the response header and carry no
value bytes.

Provider reset clears the index and aborts any pending lookup or value
reply. VPD waits for publication if its build has yet to start. A reset
during a build selects static fallback and sets `init_error`. A completed
image stays available until the VPD initialization reset. The BAR2
diagnostic continues to report the byte cache's aggregate length.

## Registers

The Alveo VPD register block occupies BAR2 + `0x1000` on both architectures:

| Offset | Register | Contents |
|--------|----------|----------|
| `0x1000` | `control` | Bit 0 masks completion and selects static VPD reads |
| `0x1004` | `status` | Completion, error, early read, elapsed milliseconds, timeout and busy (bit 18) |
| `0x1008` | `card_info` | Provider valid/error and nine-bit cache length |
| `0x100c` | `command` | Write bit 0 as one to request a rebuild while idle |

AXI-Lite accesses cross into the VPD clock domain. Host reset clears software
control registers independently of VPD initialization. Readiness is asserted
on initialization completion or error. Provider errors and the six-second
watchdog select static fallback without card-specific records.

A rebuild restarts VPD initialization and the consumer end of the card-info
crossing. The provider retains its published snapshot. PCIe configuration
access stays active and serves static VPD until initialization completes.
Rebuild requests during a build are ignored. Poll `status.busy` for build
progress even when `control.init_done_mask` is set.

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
For card-specific records the formatter buffers the value and excludes all
trailing NULs before checking output capacity and writing its length and
bytes. Values without a trailing NUL are copied in full. The formatter
preserves internal NULs, spaces and other non-NUL bytes. An all-NUL value emits a zero-length keyword.
Checksum (`RV`) padding remains binary zero-filled data.

`CLK_FREQ_HZ` must match the interface clock and be a positive multiple of
1000 Hz (default 50 MHz). Both elapsed initialization time and the watchdog
use this frequency in synthesis and simulation.

With `CARD_INFO_EN=1` (the default), initialization requests the VPD fields
from the published card-info snapshot. A valid static image is available
throughout initialization. A successful build publishes the completed
image and asserts `init_done`. If a well-formed snapshot contains none
of the requested fields, initialization completes with the static image.

The card-info length and byte address are nine bits, supporting up to 511
input bytes. Each TLV has an eight-bit key, eight-bit value length and value
bytes. Supported keys are `0x27` (card name), `0x21` (serial number), `0x28`
(controller version), `0xf0` (flash register offset) and `0xf1` (CMS register
offset). Offset values contain the complete null-terminated text for `VF`
and `VC`, including the label and hexadecimal offset. Missing keys are
omitted. A present field with zero value bytes emits a zero-length keyword.
The completed image reserves 256 bytes for card records, checksum,
padding and end tag; records exceeding that capacity select static fallback.

The static image contains no card-specific records, including `VF`/`VC`.
This applies during acquisition, in static-only mode, on initialization
failure and when diagnostic masking selects the static image.

Provider failure, an interrupted field lookup, malformed or oversized data,
or expiry of `CARD_INFO_TIMEOUT_MS` terminates initialization with
`init_error` and retains the static image. The watchdog bounds the complete
initialization, including missing byte responses. Expiry also sets sticky
`init_timeout`.
The default is 6000 ms; supported values are 1 through 16383 ms. Completion
and error persist until a rebuild or initialization reset, so late provider
results cannot replace the selected image. A host reading across successful initialization should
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

The card-info field crossing has a standalone CDC test and OOC build.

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
