module xilinx_aved_adapter (
    // -------------------------------------------------------------------------
    // AVED BD — clock and reset inputs
    // -------------------------------------------------------------------------
    input  wire        clk_pl0_100mhz,
    input  wire        rstn_pl0_100mhz,

    // -------------------------------------------------------------------------
    // AVED BD — RPU card-info AXI-Lite master (100 MHz PL domain)
    // -------------------------------------------------------------------------
    input  wire [31:0]  m_axi_card_info_awaddr,
    input  wire [2:0]   m_axi_card_info_awprot,
    input  wire         m_axi_card_info_awvalid,
    output wire         m_axi_card_info_awready,
    input  wire [31:0]  m_axi_card_info_wdata,
    input  wire [3:0]   m_axi_card_info_wstrb,
    input  wire         m_axi_card_info_wvalid,
    output wire         m_axi_card_info_wready,
    output wire [1:0]   m_axi_card_info_bresp,
    output wire         m_axi_card_info_bvalid,
    input  wire         m_axi_card_info_bready,
    input  wire [31:0]  m_axi_card_info_araddr,
    input  wire [2:0]   m_axi_card_info_arprot,
    input  wire         m_axi_card_info_arvalid,
    output wire         m_axi_card_info_arready,
    output wire [31:0]  m_axi_card_info_rdata,
    output wire [1:0]   m_axi_card_info_rresp,
    output wire         m_axi_card_info_rvalid,
    input  wire         m_axi_card_info_rready,

    // -------------------------------------------------------------------------
    // AVED BD — PCIE0 BAR2: 512-bit AXI4 master from NoC (→ AXI4-L → axil_if)
    // -------------------------------------------------------------------------
    input  wire         m_axi_pcie0_aclk,
    input  wire         m_axi_pcie0_aresetn,
    input  wire [63:0]  m_axi_pcie0_awaddr,
    input  wire [1:0]   m_axi_pcie0_awid,
    input  wire [7:0]   m_axi_pcie0_awlen,
    input  wire [2:0]   m_axi_pcie0_awsize,
    input  wire [1:0]   m_axi_pcie0_awburst,
    input  wire         m_axi_pcie0_awlock,
    input  wire [3:0]   m_axi_pcie0_awcache,
    input  wire [2:0]   m_axi_pcie0_awprot,
    input  wire [3:0]   m_axi_pcie0_awqos,
    input  wire [3:0]   m_axi_pcie0_awregion,
    input  wire [17:0]  m_axi_pcie0_awuser,
    input  wire         m_axi_pcie0_awvalid,
    output wire         m_axi_pcie0_awready,
    input  wire [511:0] m_axi_pcie0_wdata,
    input  wire [63:0]  m_axi_pcie0_wstrb,
    input  wire         m_axi_pcie0_wlast,
    input  wire         m_axi_pcie0_wvalid,
    output wire         m_axi_pcie0_wready,
    output wire [1:0]   m_axi_pcie0_bid,
    output wire [1:0]   m_axi_pcie0_bresp,
    output wire         m_axi_pcie0_bvalid,
    input  wire         m_axi_pcie0_bready,
    input  wire [63:0]  m_axi_pcie0_araddr,
    input  wire [1:0]   m_axi_pcie0_arid,
    input  wire [7:0]   m_axi_pcie0_arlen,
    input  wire [2:0]   m_axi_pcie0_arsize,
    input  wire [1:0]   m_axi_pcie0_arburst,
    input  wire         m_axi_pcie0_arlock,
    input  wire [3:0]   m_axi_pcie0_arcache,
    input  wire [2:0]   m_axi_pcie0_arprot,
    input  wire [3:0]   m_axi_pcie0_arqos,
    input  wire [3:0]   m_axi_pcie0_arregion,
    input  wire [17:0]  m_axi_pcie0_aruser,
    input  wire         m_axi_pcie0_arvalid,
    output wire         m_axi_pcie0_arready,
    output wire [511:0] m_axi_pcie0_rdata,
    output wire [1:0]   m_axi_pcie0_rid,
    output wire [1:0]   m_axi_pcie0_rresp,
    output wire         m_axi_pcie0_rlast,
    output wire         m_axi_pcie0_rvalid,
    input  wire         m_axi_pcie0_rready,

    // -------------------------------------------------------------------------
    // AVED BD — PCIE0 AXI4S streaming and control interfaces (terminated here)
    // -------------------------------------------------------------------------
    // PCIE0 H2C stream (BD master → terminated here)
    input  wire         dma0_m_axis_h2c_0_tvalid,
    input  wire [511:0] dma0_m_axis_h2c_0_tdata,
    input  wire         dma0_m_axis_h2c_0_tlast,
    output wire         dma0_m_axis_h2c_0_tready,
    input  wire [11:0]  dma0_m_axis_h2c_0_qid,
    input  wire [2:0]   dma0_m_axis_h2c_0_port_id,
    input  wire [31:0]  dma0_m_axis_h2c_0_mdata,
    input  wire [5:0]   dma0_m_axis_h2c_0_mty,
    input  wire [31:0]  dma0_m_axis_h2c_0_tcrc,
    input  wire         dma0_m_axis_h2c_0_err,
    input  wire         dma0_m_axis_h2c_0_zero_byte,

    // PCIE0 C2H stream (user logic → BD slave, terminated here)
    output wire         dma0_s_axis_c2h_0_tvalid,
    output wire [511:0] dma0_s_axis_c2h_0_tdata,
    output wire         dma0_s_axis_c2h_0_tlast,
    input  wire         dma0_s_axis_c2h_0_tready,
    output wire [11:0]  dma0_s_axis_c2h_0_ctrl_qid,
    output wire [15:0]  dma0_s_axis_c2h_0_ctrl_len,
    output wire [2:0]   dma0_s_axis_c2h_0_ctrl_port_id,
    output wire         dma0_s_axis_c2h_0_ctrl_has_cmpt,
    output wire         dma0_s_axis_c2h_0_ctrl_marker,
    output wire [5:0]   dma0_s_axis_c2h_0_mty,
    output wire [6:0]   dma0_s_axis_c2h_0_ecc,
    output wire [31:0]  dma0_s_axis_c2h_0_tcrc,

    // PCIE0 C2H completion write-back (terminated here)
    output wire         dma0_s_axis_c2h_cmpt_0_tvalid,
    output wire [511:0] dma0_s_axis_c2h_cmpt_0_data,
    output wire [1:0]   dma0_s_axis_c2h_cmpt_0_size,
    output wire [11:0]  dma0_s_axis_c2h_cmpt_0_qid,
    output wire [2:0]   dma0_s_axis_c2h_cmpt_0_port_id,
    output wire [1:0]   dma0_s_axis_c2h_cmpt_0_cmpt_type,
    output wire [15:0]  dma0_s_axis_c2h_cmpt_0_wait_pld_pkt_id,
    output wire [15:0]  dma0_s_axis_c2h_cmpt_0_dpar,
    output wire [2:0]   dma0_s_axis_c2h_cmpt_0_col_idx,
    output wire [2:0]   dma0_s_axis_c2h_cmpt_0_err_idx,
    output wire         dma0_s_axis_c2h_cmpt_0_user_trig,
    output wire         dma0_s_axis_c2h_cmpt_0_marker,
    output wire         dma0_s_axis_c2h_cmpt_0_no_wrb_marker,
    input  wire         dma0_s_axis_c2h_cmpt_0_tready,

    // PCIE0 descriptor credit in (terminated here)
    output wire [15:0]  dma0_dsc_crdt_in_0_crdt,
    output wire         dma0_dsc_crdt_in_0_dir,
    output wire         dma0_dsc_crdt_in_0_fence,
    output wire [11:0]  dma0_dsc_crdt_in_0_qid,
    output wire         dma0_dsc_crdt_in_0_valid,
    input  wire         dma0_dsc_crdt_in_0_rdy,

    // PCIE0 queue status output (terminated here)
    input  wire [63:0]  dma0_qsts_out_0_data,
    input  wire [7:0]   dma0_qsts_out_0_op,
    input  wire [2:0]   dma0_qsts_out_0_port_id,
    input  wire [12:0]  dma0_qsts_out_0_qid,
    input  wire         dma0_qsts_out_0_vld,
    output wire         dma0_qsts_out_0_rdy,

    // PCIE0 traffic manager descriptor status (terminated here)
    input  wire [15:0]  dma0_tm_dsc_sts_0_avl,
    input  wire         dma0_tm_dsc_sts_0_byp,
    input  wire         dma0_tm_dsc_sts_0_dir,
    input  wire         dma0_tm_dsc_sts_0_error,
    input  wire         dma0_tm_dsc_sts_0_irq_arm,
    input  wire         dma0_tm_dsc_sts_0_mm,
    input  wire [15:0]  dma0_tm_dsc_sts_0_pidx,
    input  wire [2:0]   dma0_tm_dsc_sts_0_port_id,
    input  wire         dma0_tm_dsc_sts_0_qen,
    input  wire [11:0]  dma0_tm_dsc_sts_0_qid,
    input  wire         dma0_tm_dsc_sts_0_qinv,
    output wire         dma0_tm_dsc_sts_0_rdy,
    input  wire         dma0_tm_dsc_sts_0_valid,

    // PCIE0 user interrupt (terminated here)
    output wire [10:0]  dma0_usr_irq_0_vec,
    output wire [12:0]  dma0_usr_irq_0_fnc,
    output wire         dma0_usr_irq_0_valid,
    input  wire         dma0_usr_irq_0_ack,
    input  wire         dma0_usr_irq_0_fail,

    // PCIE0 function level reset (terminated here)
    input  wire [12:0]  dma0_usr_flr_0_fnc,
    input  wire         dma0_usr_flr_0_set,
    output wire         dma0_usr_flr_0_clear,
    output wire [12:0]  dma0_usr_flr_0_done_fnc,
    output wire         dma0_usr_flr_0_done_vld,

    // PCIE0 configuration extension
    input  wire        pcie0_cfg_ext_read_received,
    input  wire        pcie0_cfg_ext_write_received,
    input  wire [9:0]  pcie0_cfg_ext_register_number,
    input  wire [15:0] pcie0_cfg_ext_function_number,
    input  wire [31:0] pcie0_cfg_ext_write_data,
    input  wire [3:0]  pcie0_cfg_ext_write_byte_enable,
    output wire [31:0] pcie0_cfg_ext_read_data,
    output wire        pcie0_cfg_ext_read_data_valid,

    // -------------------------------------------------------------------------
    // Shell-facing outputs
    // -------------------------------------------------------------------------
    output wire        sys_clk_100mhz, // system/debug clock → shell

    output wire        pci_rstn_in,    // PCIe endpoint reset → shell
    input  wire        pci_rstn,       // Adapted PCI reset (includes JTAG override) reset ← shell (not yet wired to CPM5)

    // AXI4-L controller — driven from PCIE0 BAR2 (aclk = clk_pl0_100mhz)
    axi4l_intf.controller axil_if,
    // RPU publication controller; addresses are local to its 4 KiB window.
    axi4l_intf.controller card_info_axil_if,
    xilinx_pci_cfg_ext_intf.controller cfg_ext_if,

    // DMA streams — both in the PCIE0 (QDMA) clock domain.  Buffering, the
    // crossing to the core clock domain, loopback and the DMA registers all
    // live above this module, in xilinx_alveo_qdma_st.
    packet_intf.tx pkt_h2c,  // H2C: host-to-core; META_WID = PKT_H2C_META_WID
    packet_intf.rx pkt_c2h   // C2H: core-to-host; META_WID = PKT_C2H_META_WID
);

    // =========================================================================
    // RPU card-info — flat AXI-Lite signals to local register interface
    // =========================================================================
    // The BD decodes the RPU window; select its local 4 KiB register offset.
    axi4l_intf_from_signals i_axi4l_intf_from_signals__card_info (
        .aclk      ( clk_pl0_100mhz ),
        .aresetn   ( rstn_pl0_100mhz ),
        .awaddr    ( {20'b0, m_axi_card_info_awaddr[11:0]} ),
        .awprot    ( m_axi_card_info_awprot ),
        .awvalid   ( m_axi_card_info_awvalid ),
        .awready   ( m_axi_card_info_awready ),
        .wdata     ( m_axi_card_info_wdata ),
        .wstrb     ( m_axi_card_info_wstrb ),
        .wvalid    ( m_axi_card_info_wvalid ),
        .wready    ( m_axi_card_info_wready ),
        .bresp     ( m_axi_card_info_bresp ),
        .bvalid    ( m_axi_card_info_bvalid ),
        .bready    ( m_axi_card_info_bready ),
        .araddr    ( {20'b0, m_axi_card_info_araddr[11:0]} ),
        .arprot    ( m_axi_card_info_arprot ),
        .arvalid   ( m_axi_card_info_arvalid ),
        .arready   ( m_axi_card_info_arready ),
        .rdata     ( m_axi_card_info_rdata ),
        .rresp     ( m_axi_card_info_rresp ),
        .rvalid    ( m_axi_card_info_rvalid ),
        .rready    ( m_axi_card_info_rready ),
        .axi4l_if  ( card_info_axil_if )
    );

    // =========================================================================
    // PCIE0 BAR2 — AXI4 (512-bit) → AXI4-L → axil_if
    //
    // The NoC delivers PCIE0 BAR2 transactions as wide AXI4.  The byte lane
    // within the 512-bit beat is selected by AxADDR[5:2] (AxSIZE signals the
    // actual transfer width).  axi4l_from_axi4_adapter extracts the active
    // 32-bit word and drives the downstream AXI4-L register fabric.
    // =========================================================================
    axi4l_intf axil_if__m_axi_pcie0_aclk ();

    axi4_intf #(
        .DATA_BYTE_WID ( 64 ),
        .ADDR_WID      ( 64 ),
        .ID_WID        ( 2  ),
        .USER_WID      ( 18 )
    ) pcie0_axi4_if (.aclk(m_axi_pcie0_aclk));

    axi4_intf_from_signals #(
        .DATA_BYTE_WID ( 64 ),
        .ADDR_WID      ( 64 ),
        .ID_WID        ( 2  ),
        .USER_WID      ( 18 )
    ) i_pcie0_from_signals (
        .aclk     ( m_axi_pcie0_aclk      ),
        .awid     ( m_axi_pcie0_awid      ),
        .awaddr   ( m_axi_pcie0_awaddr    ),
        .awlen    ( m_axi_pcie0_awlen     ),
        .awsize   ( m_axi_pcie0_awsize    ),
        .awburst  ( m_axi_pcie0_awburst   ),
        .awlock   ( m_axi_pcie0_awlock    ),
        .awcache  ( m_axi_pcie0_awcache   ),
        .awprot   ( m_axi_pcie0_awprot    ),
        .awqos    ( m_axi_pcie0_awqos     ),
        .awregion ( m_axi_pcie0_awregion  ),
        .awuser   ( m_axi_pcie0_awuser    ),
        .awvalid  ( m_axi_pcie0_awvalid   ),
        .awready  ( m_axi_pcie0_awready   ),
        .wdata    ( m_axi_pcie0_wdata     ),
        .wstrb    ( m_axi_pcie0_wstrb     ),
        .wlast    ( m_axi_pcie0_wlast     ),
        .wuser    ( '0                    ),
        .wvalid   ( m_axi_pcie0_wvalid    ),
        .wready   ( m_axi_pcie0_wready    ),
        .bid      ( m_axi_pcie0_bid       ),
        .bresp    ( m_axi_pcie0_bresp     ),
        .buser    (                       ),
        .bvalid   ( m_axi_pcie0_bvalid    ),
        .bready   ( m_axi_pcie0_bready    ),
        .arid     ( m_axi_pcie0_arid      ),
        .araddr   ( m_axi_pcie0_araddr    ),
        .arlen    ( m_axi_pcie0_arlen     ),
        .arsize   ( m_axi_pcie0_arsize    ),
        .arburst  ( m_axi_pcie0_arburst   ),
        .arlock   ( m_axi_pcie0_arlock    ),
        .arcache  ( m_axi_pcie0_arcache   ),
        .arprot   ( m_axi_pcie0_arprot    ),
        .arqos    ( m_axi_pcie0_arqos     ),
        .arregion ( m_axi_pcie0_arregion  ),
        .aruser   ( m_axi_pcie0_aruser    ),
        .arvalid  ( m_axi_pcie0_arvalid   ),
        .arready  ( m_axi_pcie0_arready   ),
        .rid      ( m_axi_pcie0_rid       ),
        .rdata    ( m_axi_pcie0_rdata     ),
        .rresp    ( m_axi_pcie0_rresp     ),
        .rlast    ( m_axi_pcie0_rlast     ),
        .ruser    (                       ),
        .rvalid   ( m_axi_pcie0_rvalid    ),
        .rready   ( m_axi_pcie0_rready    ),
        .axi4_if  ( pcie0_axi4_if         )
    );

    axi4l_from_axi4_adapter #(
        .DATA_BYTE_WID ( 64 ),
        .ADDR_WID      ( 64 ),
        .ID_WID        ( 2  ),
        .USER_WID      ( 18 )
    ) i_pcie0_axi4l_from_axi4 (
        .aclk    ( m_axi_pcie0_aclk ),
        .aresetn ( m_axi_pcie0_aresetn ),
        .axi4_if ( pcie0_axi4_if ),
        .axi4l_if( axil_if__m_axi_pcie0_aclk )
    );

    axi4l_intf_cdc i_axi4l_intf_cdc (
        .axi4l_if_from_controller ( axil_if__m_axi_pcie0_aclk ),
        .clk_to_peripheral        ( clk_pl0_100mhz ),
        .axi4l_if_to_peripheral   ( axil_if )
    );

    // =========================================================================
    // PCIE0 DMA streaming — CPM5 flat signals ↔ packet_intf
    // CPM5 uses 12-bit qid and 13-bit FLR/IRQ fnc fields.
    // =========================================================================
    xilinx_qdma_st_adapter #(
        .QID_WID ( 12 )
    ) i_xilinx_qdma_st_adapter (
        .aclk     ( m_axi_pcie0_aclk    ),
        .aresetn  ( m_axi_pcie0_aresetn ),

        // H2C
        .h2c_tvalid   ( dma0_m_axis_h2c_0_tvalid   ),
        .h2c_tdata    ( dma0_m_axis_h2c_0_tdata     ),
        .h2c_tlast    ( dma0_m_axis_h2c_0_tlast     ),
        .h2c_tready   ( dma0_m_axis_h2c_0_tready    ),
        .h2c_qid      ( dma0_m_axis_h2c_0_qid       ),
        .h2c_port_id  ( dma0_m_axis_h2c_0_port_id   ),
        .h2c_mdata    ( dma0_m_axis_h2c_0_mdata     ),
        .h2c_mty      ( dma0_m_axis_h2c_0_mty       ),
        .h2c_tcrc     ( dma0_m_axis_h2c_0_tcrc      ),
        .h2c_err      ( dma0_m_axis_h2c_0_err       ),
        .h2c_zero_byte( dma0_m_axis_h2c_0_zero_byte ),

        // C2H data
        .c2h_tvalid       ( dma0_s_axis_c2h_0_tvalid        ),
        .c2h_tdata        ( dma0_s_axis_c2h_0_tdata         ),
        .c2h_tlast        ( dma0_s_axis_c2h_0_tlast         ),
        .c2h_tready       ( dma0_s_axis_c2h_0_tready        ),
        .c2h_ctrl_qid     ( dma0_s_axis_c2h_0_ctrl_qid      ),
        .c2h_ctrl_len     ( dma0_s_axis_c2h_0_ctrl_len      ),
        .c2h_ctrl_port_id ( dma0_s_axis_c2h_0_ctrl_port_id  ),
        .c2h_ctrl_has_cmpt( dma0_s_axis_c2h_0_ctrl_has_cmpt ),
        .c2h_ctrl_marker  ( dma0_s_axis_c2h_0_ctrl_marker   ),
        .c2h_mty          ( dma0_s_axis_c2h_0_mty           ),
        .c2h_ecc          ( dma0_s_axis_c2h_0_ecc           ),
        .c2h_tcrc         ( dma0_s_axis_c2h_0_tcrc          ),

        // C2H completion
        .cmpt_tvalid          ( dma0_s_axis_c2h_cmpt_0_tvalid          ),
        .cmpt_data            ( dma0_s_axis_c2h_cmpt_0_data            ),
        .cmpt_size            ( dma0_s_axis_c2h_cmpt_0_size            ),
        .cmpt_qid             ( dma0_s_axis_c2h_cmpt_0_qid             ),
        .cmpt_port_id         ( dma0_s_axis_c2h_cmpt_0_port_id         ),
        .cmpt_cmpt_type       ( dma0_s_axis_c2h_cmpt_0_cmpt_type       ),
        .cmpt_wait_pld_pkt_id ( dma0_s_axis_c2h_cmpt_0_wait_pld_pkt_id ),
        .cmpt_dpar            ( dma0_s_axis_c2h_cmpt_0_dpar            ),
        .cmpt_col_idx         ( dma0_s_axis_c2h_cmpt_0_col_idx         ),
        .cmpt_err_idx         ( dma0_s_axis_c2h_cmpt_0_err_idx         ),
        .cmpt_user_trig       ( dma0_s_axis_c2h_cmpt_0_user_trig       ),
        .cmpt_marker          ( dma0_s_axis_c2h_cmpt_0_marker          ),
        .cmpt_no_wrb_marker   ( dma0_s_axis_c2h_cmpt_0_no_wrb_marker   ),
        .cmpt_tready          ( dma0_s_axis_c2h_cmpt_0_tready          ),

        // Descriptor credits
        .dsc_crdt_crdt ( dma0_dsc_crdt_in_0_crdt  ),
        .dsc_crdt_dir  ( dma0_dsc_crdt_in_0_dir   ),
        .dsc_crdt_fence( dma0_dsc_crdt_in_0_fence ),
        .dsc_crdt_qid  ( dma0_dsc_crdt_in_0_qid   ),
        .dsc_crdt_valid( dma0_dsc_crdt_in_0_valid  ),
        .dsc_crdt_rdy  ( dma0_dsc_crdt_in_0_rdy   ),

        // Stream interfaces
        .pkt_h2c,
        .pkt_c2h
    );

    // =========================================================================
    // PCIe function-level controls — handled at the adapter layer
    // =========================================================================

    // Queue status: consume silently
    assign dma0_qsts_out_0_rdy = 1'b1;

    // TM descriptor status: consume silently
    assign dma0_tm_dsc_sts_0_rdy = 1'b1;

    // User interrupts: not used
    assign dma0_usr_irq_0_vec   = '0;
    assign dma0_usr_irq_0_fnc   = '0;
    assign dma0_usr_irq_0_valid = 1'b0;

    // Function level reset: immediately acknowledged
    assign dma0_usr_flr_0_clear    = dma0_usr_flr_0_set;
    assign dma0_usr_flr_0_done_fnc = dma0_usr_flr_0_fnc;
    assign dma0_usr_flr_0_done_vld = dma0_usr_flr_0_set;

    // =========================================================================
    // PCIe configuration extension
    // =========================================================================
    assign cfg_ext_if.req = pcie0_cfg_ext_read_received || pcie0_cfg_ext_write_received;
    assign cfg_ext_if.wr_rd_n = pcie0_cfg_ext_write_received;
    assign cfg_ext_if.register = pcie0_cfg_ext_register_number;
    // The VPD service supports PF0/PF1. Preserve unsupported function requests
    // as an invalid function so that wider CPM5 function numbers cannot alias.
    assign cfg_ext_if.func = |pcie0_cfg_ext_function_number[15:8]
                                     ? 8'hff : pcie0_cfg_ext_function_number[7:0];
    assign cfg_ext_if.wr_data = pcie0_cfg_ext_write_data;
    assign cfg_ext_if.wr_byte_en = pcie0_cfg_ext_write_byte_enable;
    assign pcie0_cfg_ext_read_data = cfg_ext_if.rd_data;
    assign pcie0_cfg_ext_read_data_valid = cfg_ext_if.rd_vld;

    // Signal naming adaptation — AVED-specific names → functional shell names
    assign sys_clk_100mhz = clk_pl0_100mhz;
    assign pci_rstn_in = m_axi_pcie0_aresetn;

endmodule : xilinx_aved_adapter
