// Read-only card-info cache, with one outstanding byte request at a time.
interface xilinx_alveo_cardinfo_cache_intf (
    input logic clk
);
    import xilinx_alveo_cardinfo_pkg::*;

    logic                srst;
    logic                vld;
    logic                error;
    logic [LEN_WID-1:0]  len;
    logic                rd;
    logic [ADDR_WID-1:0] rd_addr;
    logic [DATA_WID-1:0] rd_data;
    logic                rd_vld;

    modport provider (
        input  clk,
        output srst,
        output vld,
        output error,
        output len,
        input  rd,
        input  rd_addr,
        output rd_data,
        output rd_vld
    );

    modport consumer (
        input  clk,
        input  srst,
        input  vld,
        input  error,
        input  len,
        output rd,
        output rd_addr,
        input  rd_data,
        input  rd_vld
    );

`ifndef SYNTHESIS
    clocking cb_provider @(posedge clk);
        input  rd, rd_addr;
        output srst, vld, error, len, rd_data, rd_vld;
    endclocking

    clocking cb_consumer @(posedge clk);
        output rd, rd_addr;
        input  srst, vld, error, len, rd_data, rd_vld;
    endclocking
`endif
endinterface : xilinx_alveo_cardinfo_cache_intf
