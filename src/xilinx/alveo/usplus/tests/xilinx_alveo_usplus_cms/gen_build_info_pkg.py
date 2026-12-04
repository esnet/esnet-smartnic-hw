"""Generate CMS build-info expectations from the top-level Vivado IP instance."""

import json
import sys
from pathlib import Path


def main(xci, output):
    ip = json.loads(Path(xci).read_text())["ip_inst"]
    parameters = ip["parameters"]["component_parameters"]
    major, minor = map(int, ip["component_reference"].rsplit(":", 1)[1].split("."))
    vivado = int(parameters["VERSION.VIV_VERSION"][0]["value"], 16)
    patch = int(parameters["VERSION.PATCH_REVISION"][0]["value"])
    core = int(ip["ip_revision"])

    Path(output).write_text(
        "package cms_expected_build_info_pkg;\n"
        f"    localparam bit [23:0] EXPECTED_VIVADO = 24'h{vivado:06x};\n"
        f"    localparam bit [31:0] EXPECTED_VERSION = 32'h{major:04x}{minor:04x};\n"
        f"    localparam bit [31:0] EXPECTED_REVISION = 32'h{patch:04x}{core:04x};\n"
        "endpackage\n"
    )


if __name__ == "__main__":
    main(*sys.argv[1:])
