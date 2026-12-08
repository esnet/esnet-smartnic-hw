module xilinx_alveo_versal_card_info_wrapper
    import xilinx_alveo_cardinfo_pkg::*;
(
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
    input  logic        card_req,
    input  logic [$bits(field_t)-1:0] card_req_field,
    output logic        card_valid,
    output logic        card_error,
    output logic [LEN_WID-1:0] card_length,
    output logic        card_rsp_valid,
    output field_status_t card_rsp_status,
    output field_len_t  card_rsp_len,
    output logic        card_data_valid,
    output cardinfo_data_t card_data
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

    assign card_info_if.req = card_req;
    assign card_info_if.req_field = field_t'(card_req_field);
    assign card_valid = card_info_if.published;
    assign card_error = card_info_if.provider_error;
    assign card_length = card_info_if.snapshot_len;
    assign card_rsp_valid = card_info_if.rsp_valid;
    assign card_rsp_status = card_info_if.rsp_status;
    assign card_rsp_len = card_info_if.rsp_len;
    assign card_data_valid = card_info_if.data_valid;
    assign card_data = card_info_if.data;

    axi4l_intf axil_cardinfo ();
    axi4l_intf_controller_term i_cardinfo_idle (.axi4l_if(axil_cardinfo));

    xilinx_alveo_versal_cardinfo DUT (.*);
endmodule : xilinx_alveo_versal_card_info_wrapper
