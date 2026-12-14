# UltraScale+ VPD

```mermaid
flowchart TD
    cms["CMS<br/>50 MHz"]
    subgraph platform["xilinx_alveo_usplus_shell"]
        subgraph hardware["xilinx_alveo_usplus"]
            provider["xilinx_alveo_usplus_cardinfo<br/>50 MHz"]
        end
        subgraph shell["xilinx_alveo_shell"]
            subgraph service["xilinx_alveo_vpd"]
                image["xilinx_alveo_vpd_image<br/>100 MHz"]
                bridge["xilinx_pci_cfg_ext_vpd<br/>100 MHz image side · 250 MHz configuration side"]
            end
        end
    end
    pci["PCIe host<br/>VPD capability on PF0 and PF1"]

    cms -->|"Card identity"| provider
    provider -->|"Named card-info fields"| image
    image -->|"VPD image bytes"| bridge
    bridge --> pci
```

The provider reads card identity from CMS and adds the flash and CMS register
offsets. The image builder requests those fields and combines them with static
product and build metadata. Both PFs read the same image.

[Common VPD service](../../README.md#vpd)
