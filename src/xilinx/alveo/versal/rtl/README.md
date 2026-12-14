# Versal Alveo RTL

`xilinx_aved_adapter` converts the AVED application endpoint's AXI, DMA and
configuration-extension signals into the shell interfaces. It also converts
the RPU card-info AXI-Lite master into the cache publication interface,
selecting the local 4 KiB register offset from the full RPU address.

The common shell's `xilinx_alveo_vpd` serves a read-only VPD image on
PCIE0 PF0 and PF1.
The image contains the product, application and build metadata, including
the build ID, Git repository/hash and UTC timestamp. It runs from the
free-running 100 MHz system clock and initializes independently of PCIe
reset. PCIe reset clears pending configuration transactions while preserving the
image. Completion drives the shell's JTAG
initialization-ready indication.

`xilinx_alveo_versal_cardinfo` supplies card identity from the RPU publication
bus. The VPD service waits for publication and includes card name (`PN`) and
serial number (`SN`) when those records are present. A terminal acquisition
failure, invalid payload or the six-second startup deadline selects static
metadata. Late publication does not replace a terminal VPD image.
The common Alveo shell supplies the VPD startup reset. `xilinx_alveo_vpd`
owns its AXI-Lite control/status registers and registered initialization-ready
indication. `xilinx_alveo_pkg` supplies
the common 100 MHz frequency; the Versal package supplies the physical
function count and provider-enablement module parameters.

The native V80 build generates `shell_build_info.svh` from the build
identity. `SHELL_VPD_*` variables provide metadata overrides; unchanged
build identities preserve the generated timestamp and source contents.

## Verification

The common Alveo `vpd/tests/xilinx_alveo_vpd_static` simulation checks the static
metadata, checksum, both PFs, independent function registers and PCIe reset
behavior.
The `tests/xilinx_aved_adapter` simulation also checks that wider CPM5
function numbers cannot alias PF0 or PF1 through the adapter.

The common Alveo `build/xilinx_alveo_vpd` provides an out-of-context synthesis build
with 100 MHz storage and 250 MHz configuration clocks.

## Host card-info registers

The Versal hardware decoder exposes the provider's host register block at
BAR2 + `0x204000`.

| Offset within BAR2 | Register | Contents |
|---|---|---|
| `0x204000` | `status` | Publication valid, busy, rejected and failed in bits 0–3, sticky lookup error in bit 4, published length in bits 13–5 |
| `0x204004` | `command` | Write bit 0 as one to clear the lookup-error diagnostic |

The provider routes host register accesses through an AXI-Lite CDC bridge
into the publication clock domain. On V80, both ports use the same
free-running 100 MHz PL clock. The host monitor takes the publication
state from the RPU-facing peripheral.
The diagnostic is set when a field lookup returns an error. Clearing it
leaves the published data and firmware status intact. A later lookup error
sets it again, and PCIe reset preserves it.

## Firmware card-info cache

`xilinx_alveo_versal_cardinfo` accepts a firmware-published byte cache through
a 32-bit AXI-Lite peripheral and exposes it through
`xilinx_alveo_cardinfo_intf`. The RPU publication port and card-info field
interface share the free-running 100 MHz PL clock. The firmware register
offsets are defined in
[the register specification](../regio/xilinx_alveo_versal_card_info.yaml).
The module implements access control and publication directly using the
generated register-package constants.

| Offset | Register | Access and meaning |
|--------|----------|--------------------|
| `0x000` | `identifier` | RO, `0x43494e46` (`CINF`) |
| `0x004` | `version` | RO, publication protocol version `1` |
| `0x008` | `capacity` | RO, maximum published length `511` |
| `0x00c` | `status` | RO, valid/busy/rejected/failed in bits 0/1/2/3 |
| `0x010` | `length` | RW staging length, 1 through 511 bytes |
| `0x014` | `command` | WO, low byte `1` publishes; `2` reports terminal failure |
| `0x100`–`0x2ff` | `payload` | RW, 128 little-endian words with byte strobes |

Firmware checks the identifier, version and capacity, writes the payload and
length, orders/completes those MMIO writes, then writes command `1`. The AXI
write response acknowledges starting publication; firmware polls `status.busy`
until it clears and checks `status.valid`. The provider checks that every byte
below `length` has been written since initialization reset, taking one clock
cycle per byte. It blocks payload, length and command changes during that scan.
The final physical byte, payload offset 511, is padding and is never published.

An invalid length or command returns AXI SLVERR and sets `rejected`. Missing
payload bytes reject publication after the scan. These failures leave the
cache unpublished and permit correction and retry; starting an accepted
publication attempt clears `rejected`. Firmware can instead report an
acquisition failure with command `2`, which asserts the provider error and
locks the cache until initialization reset. Command byte zero is a no-op;
upper command bytes are ignored. Unsupported addresses, writes to read-only
registers, reads of `command`, and changes to locked storage return SLVERR.
Zero-strobe writes to writable registers have no effect.

Successful publication atomically exposes valid and length and locks the
payload. The provider validates and indexes its private TLV snapshot on the
first field request. It serves field status, length and value through
`xilinx_alveo_cardinfo_intf`. Firmware payload readback returns zero for
bytes that have yet to be written since reset. VPD selects static fallback
on a lookup error.

`srst` is the synchronous initialization reset. It clears publication, errors,
staging length and byte coverage without resetting payload memory. AXI-Lite
`aresetn` resets only the bus protocol: it preserves staging data, an active
publication scan and the published cache. A restarting bus controller can
recognize an already-valid cache and leave it intact. Re-publication is rejected
until `srst` clears the cache.

The card-info provider accepts the existing TLV encoding:
an eight-bit key, eight-bit length including the terminating NUL, and
NUL-terminated value text. The existing VPD formatter recognizes the following
records:

| Key | Value | VPD record |
|-----|-------|------------|
| `0x27` | Card/product name and revision, e.g. `V80 A1` | `PN` |
| `0x21` | Board serial number | `SN` |

The cache stores these bytes unchanged; it does not format or trim strings.
The common VPD formatter removes trailing NULs when constructing host-visible
records and adjusts their lengths, leaving the cached TLVs unchanged.
The AMC [card-info publisher](../fw/README.md)
serializes ASDM's cached identity after board-info collection. It trims trailing
padding, joins the product name and revision with one space, then appends
exactly one NUL terminator to each PN/SN TLV value before writing it to the cache.
The generated BSP cache-address definition enables the firmware hook; hardware
without that peripheral uses no-op publication calls. Protocol checks, bounded
polling and publication diagnostics keep this path independent of AMC management
services. A restarting AMC preserves an already-published cache.


The OOC build checks synthesis and optimization. Hold closure requires
placement/routing in the integrated design.

Run the standalone cache simulation and OOC synthesis/optimization with:

```sh
make -C src/xilinx/alveo/versal/tests/xilinx_alveo_versal_card_info
make -C src/xilinx/alveo/versal/build/xilinx_alveo_versal_card_info
```

## RPU connection

The BD exposes `m_axi_card_info` from the third output of
`base_logic/rpu_sc`. RPU accesses at `0x80045000`–`0x80045fff` reach the
cache. `xilinx_aved_adapter` selects the low 12 address bits after the BD
has decoded the full RPU address. The AXI-Lite bus and cache use the
free-running 100 MHz PL clock; no new clock crossing is required there.
The common Alveo shell retains its card-info interface crossing into VPD.

A startup counter initializes the cache independently of the RPU AXI reset
and application PCIe reset. Published data survives both resets. Cache
control is accessible through the RPU window; the ESnet endpoint exposes
VPD status through its existing BAR2 registers, including provider
valid/error/length at offset `0x1008`.

`tests/xilinx_alveo_versal_vpd` checks publication before PCIe reset release,
identity and checksum on both PFs, reset retention, explicit failure,
malformed data, timeout and late-publication behavior. The PCIe adapter
suite additionally publishes through the shell's RPU interface and checks
host access through the application endpoint.
`build/xilinx_alveo_versal_vpd` synthesizes and optimizes the cache/provider,
card-info interface crossing and VPD service with 100 MHz storage and
250 MHz configuration clocks. Its explicit post-build check rejects critical
CDC findings, including CDC-10/CDC-11, and verifies that the cache is retained.

```sh
make -C src/xilinx/alveo/versal/tests/xilinx_alveo_versal_vpd
make -C src/xilinx/alveo/versal/build/xilinx_alveo_versal_vpd
```
