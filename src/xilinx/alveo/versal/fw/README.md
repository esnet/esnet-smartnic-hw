# AVED firmware integration

The native Versal image build uses the upstream AVED submodule and applies the
ordered firmware patch set in [`patches/series`](patches/series). The patches
are maintained against the AVED submodule revision recorded by this repository.

`build_pdi.sh` exports the tracked AMC firmware and selected AVED packaging
scripts into `<hardware-output>/aved`, then applies each patch with
`git apply --check` followed by `git apply`. Firmware compilation and PDI
assembly run from this copy. The AVED checkout and its generated files are
not modified or copied into the firmware build. Tracked local edits to the
exported upstream sources cause preparation to fail rather than being ignored.

Each preparation starts from upstream sources. A failed patch leaves the
previous staging tree intact. The staging manifest,
`aved/.esnet-aved-stage.json`, records the upstream revision and patch SHA-256
hashes. AMC's generated version header retains the upstream AVED identity;
the shell build identity and manifest identify the applied customization.

The combined PDI depends on the firmware sources, patch series and packaging
scripts. Changing these inputs rebuilds firmware and the combined PDI without
invalidating FPGA implementation outputs.

## Card-info publication

The AMC patch adds a separate card-info publisher and a hook after ASDM board-info
collection. It uses the cached product name, revision and serial without extra
EEPROM accesses. The V80 profile enables publication when the generated BSP
exposes `XPAR_M_AXI_CARD_INFO_BASEADDR`; otherwise publication calls are no-ops.

The publisher trims trailing spaces, NULs and `0xff` padding. It joins the
product name and nonempty revision with one space for `PN`, and publishes the
serial as `SN`. It then appends exactly one NUL terminator to each TLV value;
the TLV length includes that terminator. The RTL cache stores the resulting
bytes unchanged. When constructing host-visible VPD, the common formatter
removes trailing NULs and writes length-delimited PN/SN values. Both records use
the [card-info cache protocol](../rtl/README.md#firmware-card-info-cache).
Name and serial must be nonempty printable ASCII; revision is optional.

Protocol checks, ordered MMIO, bounded polling and diagnostics handle
publication failures independently of management initialization. An existing
valid publication survives AMC restart. Acquisition failure is reported to an
available unpublished cache; the VPD consumer controls its own deadline and
static fallback.

## Verification

The staging and packaging regression uses temporary upstream repositories and
requires no Xilinx tools:

```sh
python3 -m unittest discover -s scripts/versal/tests -v
```

To prepare patched sources and run the publisher's host tests independently:

```sh
python3 scripts/versal/prepare_aved.py \
    --source src/xilinx/aved --output /tmp/aved-build \
    --patches src/xilinx/alveo/versal/fw/patches \
    --design amd_v80_gen5x8_25.1
cmake -S /tmp/aved-build/fw/AMC/src/apps/card_info/test -B /tmp/card-info-test
cmake --build /tmp/card-info-test
ctest --test-dir /tmp/card-info-test --output-on-failure
```
