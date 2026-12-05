module xilinx_alveo_cardinfo_intf_cdc_wrapper (
    input  logic       provider_clk,
    input  logic       provider_srst,
    input  logic       provider_published,
    input  logic       provider_error,
    input  logic [8:0] provider_len,
    output logic       provider_req,
    output logic [2:0] provider_req_field,
    input  logic       provider_rsp_valid,
    input  logic [1:0] provider_rsp_status,
    input  logic [7:0] provider_rsp_len,
    input  logic       provider_data_valid,
    input  logic [7:0] provider_data,
    input  logic       consumer_clk,
    input  logic       consumer_srst,
    output logic       consumer_published,
    output logic       consumer_error,
    output logic [8:0] consumer_len,
    input  logic       consumer_req,
    input  logic [2:0] consumer_req_field,
    output logic       consumer_rsp_valid,
    output logic [1:0] consumer_rsp_status,
    output logic [7:0] consumer_rsp_len,
    output logic       consumer_data_valid,
    output logic [7:0] consumer_data
);
    import xilinx_alveo_cardinfo_pkg::*;
    xilinx_alveo_cardinfo_intf provider_if (.clk(provider_clk));
    xilinx_alveo_cardinfo_intf consumer_if (.clk(consumer_clk));

    assign provider_if.srst = provider_srst;
    assign provider_if.published = provider_published;
    assign provider_if.provider_error = provider_error;
    assign provider_if.snapshot_len = provider_len;
    assign provider_req = provider_if.req;
    assign provider_req_field = provider_if.req_field;
    assign provider_if.rsp_valid = provider_rsp_valid;
    assign provider_if.rsp_status = field_status_t'(provider_rsp_status);
    assign provider_if.rsp_len = provider_rsp_len;
    assign provider_if.data_valid = provider_data_valid;
    assign provider_if.data = provider_data;

    assign consumer_published = consumer_if.published;
    assign consumer_error = consumer_if.provider_error;
    assign consumer_len = consumer_if.snapshot_len;
    assign consumer_if.req = consumer_req;
    assign consumer_if.req_field = field_t'(consumer_req_field);
    assign consumer_rsp_valid = consumer_if.rsp_valid;
    assign consumer_rsp_status = consumer_if.rsp_status;
    assign consumer_rsp_len = consumer_if.rsp_len;
    assign consumer_data_valid = consumer_if.data_valid;
    assign consumer_data = consumer_if.data;

    xilinx_alveo_cardinfo_intf_cdc DUT (
        .consumer_srst,
        .card_info_if_from_provider ( provider_if ),
        .card_info_if_to_consumer   ( consumer_if )
    );
endmodule : xilinx_alveo_cardinfo_intf_cdc_wrapper
