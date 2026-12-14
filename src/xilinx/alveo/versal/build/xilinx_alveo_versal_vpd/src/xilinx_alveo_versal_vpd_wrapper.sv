module xilinx_alveo_versal_vpd_wrapper (
    input  logic        clk,
    input  logic        srst,
    input  logic        aresetn,
    input  logic        awvalid,
    input  logic [31:0] awaddr,
    output logic        awready,
    input  logic        wvalid,
    input  logic [31:0] wdata,
    input  logic [3:0]  wstrb,
    output logic        wready,
    output logic        bvalid,
    output logic [1:0]  bresp,
    input  logic        bready,
    input  logic        arvalid,
    input  logic [31:0] araddr,
    output logic        arready,
    output logic        rvalid,
    output logic [31:0] rdata,
    output logic [1:0]  rresp,
    input  logic        rready,
    input  logic        cfg_clk,
    input  logic        cfg_resetn,
    input  logic        cfg_req,
    input  logic        cfg_wr_rd_n,
    input  logic [9:0]  cfg_register,
    input  logic [7:0]  cfg_func,
    input  logic [31:0] cfg_wr_data,
    input  logic [3:0]  cfg_wr_byte_en,
    output logic [31:0] cfg_rd_data,
    output logic        cfg_rd_vld,
    input  logic        host_awvalid,
    input  logic [31:0] host_awaddr,
    output logic        host_awready,
    input  logic        host_wvalid,
    input  logic [31:0] host_wdata,
    input  logic [3:0]  host_wstrb,
    output logic        host_wready,
    output logic        host_bvalid,
    output logic [1:0]  host_bresp,
    input  logic        host_bready,
    output logic        ready
);
    axi4l_intf axil_if ();
    xilinx_alveo_cardinfo_intf card_info_if (.clk(clk));

    assign axil_if.aclk = clk;
    assign axil_if.aresetn = aresetn;
    assign axil_if.awvalid = awvalid;
    assign axil_if.awaddr = awaddr;
    assign axil_if.awprot = '0;
    assign awready = axil_if.awready;
    assign axil_if.wvalid = wvalid;
    assign axil_if.wdata = wdata;
    assign axil_if.wstrb = wstrb;
    assign wready = axil_if.wready;
    assign bvalid = axil_if.bvalid;
    assign bresp = axil_if.bresp;
    assign axil_if.bready = bready;
    assign axil_if.arvalid = arvalid;
    assign axil_if.araddr = araddr;
    assign axil_if.arprot = '0;
    assign arready = axil_if.arready;
    assign rvalid = axil_if.rvalid;
    assign rdata = axil_if.rdata;
    assign rresp = axil_if.rresp;
    assign axil_if.rready = rready;

    axi4l_intf axil_cardinfo ();
    axi4l_intf_controller_term i_cardinfo_idle (.axi4l_if(axil_cardinfo));

    xilinx_alveo_versal_cardinfo i_cache (.*);

    xilinx_alveo_cardinfo_intf consumer_if (.clk(clk));
    logic card_info_consumer_srst;
    xilinx_alveo_cardinfo_intf_cdc i_card_info_cdc (
        .consumer_srst ( card_info_consumer_srst ),
        .card_info_if_from_provider ( card_info_if ),
        .card_info_if_to_consumer ( consumer_if )
    );

    xilinx_pci_cfg_ext_intf cfg_ext_if (.clk(cfg_clk));
    assign cfg_ext_if.req = cfg_req;
    assign cfg_ext_if.wr_rd_n = cfg_wr_rd_n;
    assign cfg_ext_if.register = cfg_register;
    assign cfg_ext_if.func = cfg_func;
    assign cfg_ext_if.wr_data = cfg_wr_data;
    assign cfg_ext_if.wr_byte_en = cfg_wr_byte_en;
    assign cfg_rd_data = cfg_ext_if.rd_data;
    assign cfg_rd_vld = cfg_ext_if.rd_vld;

    logic cfg_srst;
    sync_areset i_sync_areset__cfg (
        .rst_in ( cfg_resetn ),
        .clk_out ( clk ),
        .rst_out ( cfg_srst )
    );

    axi4l_intf host_if ();
    axi4l_intf_from_signals i_host (
        .aclk ( cfg_clk ),
        .aresetn ( cfg_resetn ),
        .awvalid ( host_awvalid ),
        .awready ( host_awready ),
        .awaddr ( host_awaddr ),
        .awprot ( 3'b0 ),
        .wvalid ( host_wvalid ),
        .wready ( host_wready ),
        .wdata ( host_wdata ),
        .wstrb ( host_wstrb ),
        .bvalid ( host_bvalid ),
        .bready ( host_bready ),
        .bresp ( host_bresp ),
        .arvalid ( 1'b0 ),
        .arready (),
        .araddr ( 32'b0 ),
        .arprot ( 3'b0 ),
        .rvalid (),
        .rready ( 1'b0 ),
        .rdata (),
        .rresp (),
        .axi4l_if ( host_if )
    );

    xilinx_alveo_vpd #(
        .CARD_INFO_EN ( 1 )
    ) i_vpd (
        .clk,
        .srst,
        .cfg_srst,
        .ready,
        .cfg_ext_if,
        .axil_if ( host_if ),
        .card_info_consumer_srst,
        .card_info_if ( consumer_if )
    );
endmodule : xilinx_alveo_versal_vpd_wrapper
