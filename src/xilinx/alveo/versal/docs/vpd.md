# Versal VPD

```mermaid
flowchart TD
    rpu["RPU firmware"]
    subgraph platform["xilinx_alveo_versal_shell"]
        provider["xilinx_alveo_versal_cardinfo<br/>100 MHz"]
        subgraph shell["xilinx_alveo_shell"]
            subgraph service["xilinx_alveo_vpd"]
                image["xilinx_alveo_vpd_image<br/>100 MHz"]
                bridge["xilinx_pci_cfg_ext_vpd<br/>100 MHz image side · 250 MHz configuration side"]
            end
        end
    end
    pci["PCIe host<br/>VPD capability on PF0 and PF1"]

    rpu -->|"Card name and serial number<br/>100 MHz PL AXI-Lite"| provider
    provider -->|"Named card-info fields"| image
    image -->|"VPD image bytes"| bridge
    bridge --> pci
```

The provider caches the identity published by the RPU. The image builder
requests the card name and serial number and combines them with static product
and build metadata. Both PFs read the same image.

[Common VPD service](../../README.md#vpd)
