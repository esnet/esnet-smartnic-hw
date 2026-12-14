// Single-outstanding lookup against a published card-info snapshot.
interface xilinx_alveo_cardinfo_intf (
    input logic clk
);
    import xilinx_alveo_cardinfo_pkg::*;

    logic               srst;
    logic [LEN_WID-1:0] snapshot_len;
    logic               published;
    logic               provider_error;
    logic               req;
    field_t             req_field;
    logic               rsp_valid;
    field_status_t      rsp_status;
    field_len_t         rsp_len;
    logic               data_valid;
    cardinfo_data_t     data;

    // Pulse req after publication and after the prior reply completes. The
    // header precedes the value. Only FOUND replies carry rsp_len data bytes.
    // The consumer accepts every valid beat. Reset aborts the current reply.
    modport provider (
        input  clk, req, req_field,
        output srst, published, provider_error, snapshot_len, rsp_valid, rsp_status, rsp_len, data_valid, data
    );

    modport consumer (
        input  clk, srst, published, provider_error, snapshot_len, rsp_valid, rsp_status, rsp_len, data_valid, data,
        output req, req_field
    );

`ifndef SYNTHESIS
    // Verification consumer samples the response as the RTL would at clk.
    clocking cb @(posedge clk);
        default input #1step output #0;
        output req, req_field;
        input srst, published, provider_error, snapshot_len;
        input rsp_valid, rsp_status, rsp_len, data_valid, data;
    endclocking
`endif
endinterface : xilinx_alveo_cardinfo_intf
