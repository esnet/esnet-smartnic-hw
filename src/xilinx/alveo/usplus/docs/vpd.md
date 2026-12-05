# UltraScale+ VPD architecture

```mermaid
flowchart LR
    host["PCIe host"]

    subgraph platform["xilinx_alveo_usplus_shell"]
        subgraph hw["xilinx_alveo_usplus"]
            subgraph host_rtl["xilinx_alveo_usplus_host"]
                qdma["xilinx_alveo_usplus_qdma_wrapper<br/>QDMA endpoint"]
                host_cdc["AXI-Lite CDC<br/>250 to 125 MHz"]
            end
            hw_decode["xilinx_alveo_usplus_decoder"]
            cms_cdc["CMS AXI-Lite CDC<br/>125 to 50 MHz"]

            subgraph provider["xilinx_alveo_usplus_cardinfo"]
                fetch["xilinx_alveo_usplus_cms_cardinfo<br/>Acquisition FSM, AXI-Lite mux, CMS TLV cache"]
                lookup["xilinx_alveo_cardinfo_lookup<br/>50 MHz"]
                status_cdc["sync_bus_sampled<br/>50 to 125 MHz"]
                card_regs["cardinfo_reg_blk<br/>Read-only acquisition status"]
            end
        end

        subgraph common["xilinx_alveo_shell"]
            bar_decode["xilinx_alveo_shell_decoder"]
            field_cdc["xilinx_alveo_cardinfo_intf_cdc<br/>50 to 100 MHz"]
            subgraph vpd["xilinx_alveo_vpd"]
                cfg["xilinx_pci_cfg_ext_vpd<br/>PF0 and PF1 control/data, 250 to 100 MHz CDC"]
                image["xilinx_alveo_vpd_image<br/>Shared read-only image, 100 MHz"]
                vpd_cdc["AXI-Lite CDC<br/>125 to 100 MHz"]
                vpd_regs["xilinx_alveo_vpd_reg_blk"]
            end
        end
    end

    cms["xilinx_alveo_usplus_cms<br/>Board RTL, 50 MHz"]

    host <-->|"Config space 0xb0 and BAR2"| qdma
    qdma <-->|"xilinx_pci_cfg_ext_intf"| cfg
    cfg <-->|"pci_vpd_intf byte access"| image
    qdma <--> host_cdc
    host_cdc <-->|"BAR2 AXI-Lite"| bar_decode
    bar_decode <-->|"0x1000 VPD"| vpd_cdc
    vpd_cdc <--> vpd_regs
    vpd_regs <-->|"Mask, rebuild, and image status"| image
    field_cdc -->|"Provider status"| vpd_regs
    bar_decode <-->|"0x200000 hardware window"| hw_decode
    hw_decode <-->|"0x200100 card-info"| card_regs
    fetch -->|"Acquisition result and raw length"| status_cdc
    status_cdc --> card_regs
    hw_decode <-->|"0x240000 CMS"| cms_cdc
    cms_cdc <-->|"Host access after acquisition"| fetch
    fetch <-->|"AXI-Lite"| cms
    fetch <-->|"Private TLV byte reads"| lookup
    lookup <-->|"xilinx_alveo_cardinfo_intf"| field_cdc
    field_cdc <-->|"Field requests, replies, and publication status"| image
```

The provider prepends flash and CMS BAR2 offsets to the CMS TLV view before
lookup. The acquisition FSM gives the host access to CMS after acquisition
finishes. The provider's BAR2 status reports the raw CMS cache length, while
the common VPD block reports the length of the view supplied to lookup.

The image builder combines named fields with static product and build metadata.
It serves static VPD during initialization, during a rebuild, or after a build
failure. PCIe reset flushes configuration transactions. CMS acquisition and
image initialization use startup resets. The VPD rebuild command uses the
provider's existing snapshot.

See the [UltraScale+ management documentation](../README.md#vpd-and-initialization-status)
and [common VPD register map](../../README.md#registers).
