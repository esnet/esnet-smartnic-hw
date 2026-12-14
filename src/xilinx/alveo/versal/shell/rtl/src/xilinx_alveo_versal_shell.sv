// =========================================================================
// xilinx_alveo_versal_shell
//
// Versal-specific Alveo shell layer.  Sits between the AVED block design
// (via xilinx_aved_adapter) and the platform-agnostic ESnet shell-core
// boundary (shell_intf).
//
// Responsibilities:
//   - Instantiate xilinx_alveo_shell for common Alveo platform functionality:
//     JTAG VIO PCIe reset override and top-level hw/core AXI-L decoder.
//   - Pass the core AXI-L sub-space to the shell-core boundary (shell_intf).
//   - Terminate network port and DMA streaming interfaces pending
//     DCMAC and QDMA subsystem implementation.
// =========================================================================
module xilinx_alveo_versal_shell
    import shell_pkg::*;
    import xilinx_qdma_pkg::*;
#(
    parameter bit [31:0] BUILD_TIMESTAMP     = 32'h0,
    parameter            PRODUCT_ID          = "ESnet SmartNIC",
    parameter            APPLICATION_ID      = "(empty)",
    parameter bit [31:0] BUILD_ID            = 0,
    parameter            BUILD_GIT_REPO      = "(empty)",
    parameter            BUILD_GIT_HASH      = "(empty)",
    parameter            BUILD_TIMESTAMP_STR = "(empty)"
) (
    // -------------------------------------------------------------------------
    // From/to Versal hardware layer
    // -------------------------------------------------------------------------
    // System clock — sourced from the PMC crystal oscillator via the CRP.
    // Independent of PCIe, HBM, and PS state; available immediately after
    // device power-on.
    input  wire logic       sys_clk_100mhz,

    // PCIe reset (JTAG VIO overrride interface)
    input  wire logic       pci_rstn_in, // Incoming PCIe endpoint reset
    output wire logic       pci_rstn,    // Outgoing PCI reset (includes JTAG override)

    input  wire logic       gt_ref_clk0_n,
    input  wire logic       gt_ref_clk0_p,

    input  wire logic [1:0][3:0] gt_rxp_in,
    input  wire logic [1:0][3:0] gt_rxn_in,
    output wire logic [1:0][3:0] gt_txp_out,
    output wire logic [1:0][3:0] gt_txn_out,

    // Management AXI4-Lite
    axi4l_intf.peripheral   axil_top,    // AXI-L interface from PCIe core
    xilinx_pci_cfg_ext_intf.peripheral cfg_ext_if,
    // RPU publication bus, synchronous to sys_clk_100mhz.
    axi4l_intf.peripheral   card_info_axil_if,

    // DMA streams to/from xilinx_aved_adapter, in the PCIE0 (QDMA) clock
    // domain.  The crossing to core_clk happens in xilinx_alveo_shell.
    input  wire logic       dma_aclk,
    input  wire logic       dma_aresetn,
    packet_intf.rx          pkt_h2c_dma,  // H2C from CPM5 QDMA; META_WID = PKT_H2C_META_WID
    packet_intf.tx          pkt_c2h_dma,  // C2H to CPM5 QDMA;   META_WID = PKT_C2H_META_WID

    // -------------------------------------------------------------------------
    // To/from application core — standard ESnet shell-core boundary
    // -------------------------------------------------------------------------
    shell_intf.shell        shell_if
);

    // =========================================================================
    // Firmware card-info cache in the free-running system clock domain
    // =========================================================================
    axi4l_intf axil_cardinfo ();
    xilinx_alveo_cardinfo_intf card_info_if (.clk(sys_clk_100mhz));
    logic [4:0] card_info_startup_count = '0;
    logic card_info_srst = 1'b1;

    // Initialization reset is independent of PCIe and the RPU bus protocol.
    always_ff @(posedge sys_clk_100mhz) begin
        if (!(&card_info_startup_count))
            card_info_startup_count <= card_info_startup_count + 1'b1;
        card_info_srst <= !(&card_info_startup_count);
    end

    xilinx_alveo_versal_cardinfo i_xilinx_alveo_versal_card_info (
        .srst ( card_info_srst ),
        .axil_if ( card_info_axil_if ),
        .axil_cardinfo,
        .card_info_if
    );

    // =========================================================================
    // Interfaces for the hw/core AXI-L decoder outputs
    // =========================================================================
    axi4l_intf #() axil_hw   ();
    axi4l_intf #() axil_core ();

    // =========================================================================
    // Core clock
    //
    // Synthesised from the free-running 100 MHz PMC reference, which is
    // available immediately after power-on and independent of PCIe and PS
    // state.  This is the domain the core runs in: shell_if.clk, the port
    // interfaces and the DMA streams all derive from it.  The crossings to
    // the management domain are made in xilinx_alveo_qdma_st (DMA) and in
    // the core itself (registers, via shell_if.mgmt_clk).
    //
    // The core is held in reset until the management reset releases and the
    // MMCM locks; sync_reset retimes that into the core domain.
    // =========================================================================
    wire core_clk;
    wire core_clk_locked;
    wire core_srst;

    xilinx_versal_core_clk i_xilinx_versal_core_clk (
        .clk_in1  ( sys_clk_100mhz  ),
        .clk_out1 ( core_clk        ),
        .locked   ( core_clk_locked )
    );

    sync_reset i_sync_reset__core (
        .clk_in  ( axil_top.aclk                       ),
        .rst_in  ( axil_top.aresetn && core_clk_locked ),
        .clk_out ( core_clk                            ),
        .rst_out ( core_srst                           )
    );

    // =========================================================================
    // DMA streaming interfaces
    //
    // xilinx_alveo_qdma_st, inside the common Alveo shell, crosses both
    // directions from the QDMA clock into the core clock domain and presents
    // them already converted to shell-typed axi4s, so they pass straight to
    // shell_adapter__shell below.
    // =========================================================================
    axi4s_intf #(
        .DATA_BYTE_WID ( shell_if.DMA_ST_DATA_BYTE_WID ),
        .TID_WID       ( shell_if.DMA_ST_AXIS_TID_WID  ),
        .TDEST_WID     ( DMA_ST_AXIS_TDEST_WID         ),
        .TUSER_WID     ( DMA_ST_AXIS_TUSER_WID         )
    ) axis_h2c (.aclk(core_clk));

    axi4s_intf #(
        .DATA_BYTE_WID ( shell_if.DMA_ST_DATA_BYTE_WID ),
        .TID_WID       ( shell_if.DMA_ST_AXIS_TID_WID  ),
        .TDEST_WID     ( DMA_ST_AXIS_TDEST_WID         ),
        .TUSER_WID     ( DMA_ST_AXIS_TUSER_WID         )
    ) axis_c2h (.aclk(core_clk));

    // =========================================================================
    // Common Alveo shell — JTAG reset control and top-level hw/core decoder
    // =========================================================================
    logic pci_rstn__100mhz;

    // Configuration access and JTAG observe the same endpoint reset release.
    sync_areset #(
        .OUTPUT_ACTIVE_LOW ( 1 )
    ) i_sync_areset__pci (
        .rst_in  ( pci_rstn_in ),
        .clk_out ( sys_clk_100mhz ),
        .rst_out ( pci_rstn__100mhz )
    );

    // DMA streaming registers, decoded from the hw sub-space below.
    axi4l_intf #() axil_qdma_st ();

    xilinx_alveo_shell #(
        .QID_WID              ( QID_WID ),
        .NUM_PHYS_FUNC        ( xilinx_alveo_versal_pkg::NUM_PHYS_FUNC ),
        .VPD_CLK_FREQ_HZ      ( xilinx_alveo_pkg::VPD_CLK_FREQ_HZ ),
        .CARD_INFO_EN         ( xilinx_alveo_versal_pkg::CARD_INFO_EN ),
        .PRODUCT_ID           ( PRODUCT_ID ),
        .APPLICATION_ID       ( APPLICATION_ID ),
        .BUILD_ID             ( BUILD_ID ),
        .BUILD_GIT_REPO       ( BUILD_GIT_REPO ),
        .BUILD_GIT_HASH       ( BUILD_GIT_HASH ),
        .BUILD_TIMESTAMP_STR  ( BUILD_TIMESTAMP_STR )
    ) i_xilinx_alveo_shell (
        .sys_clk_100mhz  ( sys_clk_100mhz ),
        .card_info_if,
        .cfg_ext_if,
        .pci_rstn_in     ( pci_rstn__100mhz ),
        .cfg_srst        ( !pci_rstn__100mhz ),
        .pci_rstn_out    ( pci_rstn ),
        .core_clk,
        .core_srst,
        .dma_aclk,
        .dma_aresetn,
        .axil_top,
        .axil_hw,
        .axil_core,
        .axil_qdma_st     ( axil_qdma_st ),
        .pkt_h2c_dma,
        .pkt_c2h_dma,
        .axis_h2c,
        .axis_c2h
    );

    // =========================================================================
    // Versal Alveo hw decoder
    // =========================================================================
    axi4l_intf #() axil_dcmac [2] ();

    xilinx_alveo_versal_decoder i_xilinx_alveo_versal_decoder (
        .axil_if        ( axil_hw       ),
        .qdma_axil_if   ( axil_qdma_st  ),
        .cardinfo_axil_if ( axil_cardinfo ),
        .dcmac0_axil_if ( axil_dcmac[0] ),
        .dcmac1_axil_if ( axil_dcmac[1] )
    );

    // Terminate DCMAC AXI-L interfaces — pending DCMAC register map
    axi4l_intf_peripheral_term i_axi4l_term__dcmac1 (.axi4l_if (axil_dcmac[1]));


    // =========================================================================
    // Network port interfaces (DCMAC)
    // =========================================================================
    logic axis_clk_out;

    axi4s_intf #(
        .DATA_BYTE_WID ( shell_if.PORT_DATA_BYTE_WID ),
        .TID_WID       ( PORT_AXIS_TID_WID ),
        .TDEST_WID     ( PORT_AXIS_TDEST_WID ),
        .TUSER_WID     ( PORT_AXIS_TUSER_WID )
    ) axis_port_rx [shell_if.NUM_PORTS] (.aclk(axis_clk_out));  // todo: separate ifs

    axi4s_intf #(
        .DATA_BYTE_WID ( shell_if.PORT_DATA_BYTE_WID ),
        .TID_WID       ( PORT_AXIS_TID_WID ),
        .TDEST_WID     ( PORT_AXIS_TDEST_WID ),
        .TUSER_WID     ( PORT_AXIS_TUSER_WID )
    ) axis_port_tx [shell_if.NUM_PORTS] (.aclk(axis_clk_out));  // todo: separate ifs

    dcmac_wrapper dcmac_wrapper_0 (
        .gt_ref_clk0_p ( gt_ref_clk0_p  ),
        .gt_ref_clk0_n ( gt_ref_clk0_n  ),
        .gt_rxp_in     ( gt_rxp_in      ),
        .gt_rxn_in     ( gt_rxn_in      ),
        .gt_txp_out    ( gt_txp_out     ),
        .gt_txn_out    ( gt_txn_out     ),
        .init_clk      ( sys_clk_100mhz ),
        .axis_clk_out  ( axis_clk_out   ),
        .axis_rx       ( axis_port_rx   ),
        .axis_tx       ( axis_port_tx   ),
        .axil_if       ( axil_dcmac[0]  )
    );


    // =========================================================================
    // Convert SV interfaces to flat shell_intf representation.
    //
    // The core runs on core_clk; mgmt_clk carries the management clock, and
    // the core crosses between them itself (its registers hang off mgmt_clk
    // via shell_adapter__core).  port_clk follows core_clk pending per-port
    // clock support.
    // =========================================================================
    shell_adapter__shell i_shell_adapter__shell (
        .shell_if,
        .clk        ( core_clk  ),
        .srst       ( core_srst ),
        .mgmt_clk   ( axil_core.aclk    ),
        .mgmt_srst  ( ~axil_core.aresetn ),
        .clk_100mhz ( sys_clk_100mhz ),
        .port_clk   ( {axis_port_rx[1].aclk, axis_port_rx[0].aclk} ),
        .port_srst  ( '{default: 1'b0} ),     // presently unused by smartnic core
        .axil_if    ( axil_core ),
        .axis_port_rx,
        .axis_port_tx,
        .axis_h2c,
        .axis_c2h
    );

endmodule : xilinx_alveo_versal_shell
