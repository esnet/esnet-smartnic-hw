# Versal VPD architecture

```mermaid
flowchart LR
    host["PCIe host"]

    subgraph av80["V80 esnet_smartnic"]
        subgraph bd["xilinx_aved block design"]
            endpoint["CPM5 PCIE0<br/>Application endpoint"]
            rpu["AMC firmware on the RPU"]
            rpu_sc["base_logic/rpu_sc"]
        end

        subgraph adapter["xilinx_aved_adapter"]
            cfg_pins["Configuration-extension signal adapter"]
            bar_cdc["AXI4 to AXI-Lite and CDC<br/>PCIe to 100 MHz"]
            rpu_pins["Publication signal adapter<br/>Selects low 12 address bits"]
        end
        debug["xilinx_aved_debug<br/>BAR2 AXI-Lite"]

        subgraph platform["xilinx_alveo_versal_shell"]
            hw_decode["xilinx_alveo_versal_decoder"]

            subgraph provider["xilinx_alveo_versal_cardinfo · 100 MHz"]
                cache["RPU publication peripheral<br/>Coverage check and private TLV cache"]
                lookup["xilinx_alveo_cardinfo_lookup"]
                lookup_error["Sticky lookup-error flag"]
                card_cdc["Host AXI-Lite CDC"]
                card_regs["cardinfo_reg_blk<br/>Publication status and lookup-error clear"]
            end

            subgraph common["xilinx_alveo_shell"]
                bar_decode["xilinx_alveo_shell_decoder"]
                field_cdc["xilinx_alveo_cardinfo_intf_cdc<br/>100 MHz on both ports"]
                subgraph vpd["xilinx_alveo_vpd"]
                    cfg["xilinx_pci_cfg_ext_vpd<br/>PF0 and PF1 control/data, PCIe to 100 MHz CDC"]
                    image["xilinx_alveo_vpd_image<br/>Shared read-only image, 100 MHz"]
                    vpd_cdc["VPD AXI-Lite CDC"]
                    vpd_regs["xilinx_alveo_vpd_reg_blk"]
                end
            end
        end
    end

    host <-->|"Config space 0xb0 and BAR2"| endpoint
    endpoint <-->|"Legacy configuration extension"| cfg_pins
    cfg_pins <-->|"xilinx_pci_cfg_ext_intf"| cfg
    cfg <-->|"pci_vpd_intf byte access"| image
    endpoint <-->|"BAR2 AXI4 via NoC"| bar_cdc
    bar_cdc <--> debug
    debug <--> bar_decode
    bar_decode <-->|"0x1000 VPD"| vpd_cdc
    vpd_cdc <--> vpd_regs
    vpd_regs <-->|"Mask, rebuild, and image status"| image
    field_cdc -->|"Provider status"| vpd_regs
    bar_decode <-->|"0x200000 hardware window"| hw_decode
    hw_decode <-->|"0x204000 card-info"| card_cdc
    card_cdc <--> card_regs
    cache -->|"Publication state and length"| card_regs
    lookup -->|"Field error"| lookup_error
    lookup_error <-->|"Status and clear command"| card_regs
    rpu <-->|"Publication at 0x80045000"| rpu_sc
    rpu_sc <-->|"m_axi_card_info"| rpu_pins
    rpu_pins <-->|"AXI-Lite, 100 MHz"| cache
    cache <-->|"Private TLV byte reads"| lookup
    lookup <-->|"xilinx_alveo_cardinfo_intf"| field_cdc
    field_cdc <-->|"Field requests, replies, and publication status"| image
```

The RPU publishes card name and serial number into the provider's cache.
The image builder combines those fields with static product and build
metadata. It serves static VPD during initialization, during a rebuild,
or after a build failure.

PCIe reset flushes configuration transactions. The provider and image
builder use startup resets, so the published cache and completed image
survive PCIe reset. A VPD rebuild uses the existing RPU snapshot. Clearing
the host lookup-error diagnostic leaves the publication state intact.

See the [Versal card-info register and publication documentation](../rtl/README.md#host-card-info-registers)
and [common VPD register map](../../README.md#registers).
