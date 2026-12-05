// Acquire CMS card information and serve named fields in the CMS clock domain.
module xilinx_alveo_usplus_cardinfo #(
    parameter logic [31:0] FLASH_REG_OFFSET = 32'h00220000,
    parameter logic [31:0] CMS_REG_OFFSET   = 32'h00240000,
    parameter int FETCH_TIMEOUT_CYCLES = 275_000_000
) (
    input logic cms_srst,
    axi4l_intf.peripheral axil_from_controller,
    axi4l_intf.controller axil_to_cms,
    xilinx_alveo_cardinfo_intf.provider card_info_if,
    output logic [7:0] cms_card_info_len,
    output logic error_fetch_timeout,
    output logic error_boot_timeout,
    output logic error_bad_axil_transaction,
    output logic error_card_info_length
);
    wire cms_clk = card_info_if.clk;
    logic cms_card_info_vld;
    logic cms_card_info_rd;
    logic [7:0] cms_card_info_rd_addr;
    logic [7:0] cms_card_info_rd_data;
    logic cms_card_info_rd_vld;
    xilinx_alveo_cardinfo_cache_intf cache_if (.clk(cms_clk));

    xilinx_alveo_usplus_cms_cardinfo #(
        .FETCH_TIMEOUT_CYCLES ( FETCH_TIMEOUT_CYCLES )
    ) i_cms_cardinfo (
        .cms_clk, .cms_srst, .axil_from_controller, .axil_to_cms,
        .card_info_vld     ( cms_card_info_vld ),
        .card_info_len     ( cms_card_info_len ),
        .card_info_rd      ( cms_card_info_rd ),
        .card_info_rd_addr ( cms_card_info_rd_addr ),
        .card_info_rd_data ( cms_card_info_rd_data ),
        .card_info_rd_vld  ( cms_card_info_rd_vld ),
        .error_fetch_timeout, .error_boot_timeout,
        .error_bad_axil_transaction, .error_card_info_length
    );

    xilinx_alveo_usplus_vpd_cardinfo #(
        .FLASH_REG_OFFSET(FLASH_REG_OFFSET), .CMS_REG_OFFSET(CMS_REG_OFFSET)
    ) i_cache_view (
        .clk               ( cms_clk ),
        .srst              ( cms_srst ),
        .source_vld        ( cms_card_info_vld ),
        .source_len        ( cms_card_info_len ),
        .source_rd         ( cms_card_info_rd ),
        .source_rd_addr    ( cms_card_info_rd_addr ),
        .source_rd_data    ( cms_card_info_rd_data ),
        .source_rd_vld     ( cms_card_info_rd_vld ),
        .card_info_vld     ( cache_if.vld ),
        .card_info_len     ( cache_if.len ),
        .card_info_rd      ( cache_if.rd ),
        .card_info_rd_addr ( cache_if.rd_addr ),
        .card_info_rd_data ( cache_if.rd_data ),
        .card_info_rd_vld  ( cache_if.rd_vld )
    );

    assign cache_if.srst = cms_srst;
    assign cache_if.error = error_fetch_timeout || error_boot_timeout
                         || error_bad_axil_transaction || error_card_info_length;
    xilinx_alveo_cardinfo_lookup i_cardinfo_lookup (.cache_if, .field_if(card_info_if));
endmodule : xilinx_alveo_usplus_cardinfo
