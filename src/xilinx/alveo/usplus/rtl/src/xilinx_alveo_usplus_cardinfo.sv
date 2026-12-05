// Acquire CMS card information and serve named fields in the CMS clock domain.
module xilinx_alveo_usplus_cardinfo #(
    parameter logic [31:0] FLASH_REG_OFFSET = 32'h00220000,
    parameter logic [31:0] CMS_REG_OFFSET   = 32'h00240000,
    parameter int FETCH_TIMEOUT_CYCLES = 275_000_000
) (
    input logic cms_srst,
    axi4l_intf.peripheral axil_from_controller,
    axi4l_intf.controller axil_to_cms,
    axi4l_intf.peripheral axil_cardinfo,
    xilinx_alveo_cardinfo_intf.provider card_info_if
);
    wire cms_clk = card_info_if.clk;
    logic [7:0] cms_card_info_len;
    logic error_fetch_timeout;
    logic error_boot_timeout;
    logic error_bad_axil_transaction;
    logic error_card_info_length;
    logic cms_card_info_vld;
    logic cms_card_info_rd;
    logic [7:0] cms_card_info_rd_addr;
    logic [7:0] cms_card_info_rd_data;
    logic cms_card_info_rd_vld;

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

    // Host diagnostics sample the management-domain status as one word.
    cardinfo_reg_intf reg_if ();
    cardinfo_reg_blk i_reg_blk (
        .axil_if    ( axil_cardinfo ),
        .reg_blk_if ( reg_if )
    );

    cardinfo_reg_pkg::reg_status_t status;
    assign status = '{
        valid: card_info_if.published,
        length: cms_card_info_len,
        error_card_info_length: error_card_info_length,
        error_bad_axil_transaction: error_bad_axil_transaction,
        error_boot_timeout: error_boot_timeout,
        error_fetch_timeout: error_fetch_timeout
    };

    assign reg_if.status_nxt_v = 1'b1;
    sync_bus_sampled #(.DATA_WID($bits(status)), .RST_VALUE('0)) i_sync_bus_sampled__status (
        .clk_in   ( cms_clk ),
        .rst_in   ( cms_srst ),
        .data_in  ( status ),
        .clk_out  ( axil_cardinfo.aclk ),
        .rst_out  ( !axil_cardinfo.aresetn ),
        .data_out ( reg_if.status_nxt )
    );

    logic [8:0] cache_len;
    logic cache_rd;
    logic [8:0] cache_rd_addr;
    logic [7:0] cache_rd_data;
    logic cache_rd_valid;

    // =========================================================================
    // Static card attributes
    // =========================================================================
    function automatic logic [7:0][7:0] hex_string(input logic [31:0] value);
        for (int i = 0; i < 8; i++) begin
            hex_string[i] = value[i*4 +: 4] > 9
                          ? value[i*4 +: 4] - 10 + "a"
                          : value[i*4 +: 4] + "0";
        end
    endfunction

    function automatic int hex_length(input logic [31:0] value);
        for (int i = 7; i > 0; i--) begin
            if (value[i*4 +: 4] != 0) return i + 1;
        end
        return 1;
    endfunction

    localparam logic [7:0][7:0] FLASH_HEX = hex_string(FLASH_REG_OFFSET);
    localparam logic [7:0][7:0] CMS_HEX = hex_string(CMS_REG_OFFSET);
    localparam int FLASH_HEX_LEN = hex_length(FLASH_REG_OFFSET);
    localparam int CMS_HEX_LEN = hex_length(CMS_REG_OFFSET);
    localparam FLASH_LABEL = "Flash offset  : 0x";
    localparam CMS_LABEL = "CMS offset    : 0x";
    localparam logic [7:0] FLASH_LEN = $bits(FLASH_LABEL)/8 + FLASH_HEX_LEN + 1;
    localparam logic [7:0] CMS_LEN = $bits(CMS_LABEL)/8 + CMS_HEX_LEN + 1;
    localparam int PREFIX_LEN = 4 + int'(FLASH_LEN) + int'(CMS_LEN);
    localparam int PREFIX_ADDR_WID = $clog2(PREFIX_LEN);
    localparam logic [0:PREFIX_LEN-1][7:0] PREFIX = {
        xilinx_alveo_cardinfo_pkg::CARD_INFO_KEY__FLASH_REG_OFFSET,
        FLASH_LEN, FLASH_LABEL, FLASH_HEX[FLASH_HEX_LEN-1:0], 8'b0,
        xilinx_alveo_cardinfo_pkg::CARD_INFO_KEY__CMS_REG_OFFSET,
        CMS_LEN, CMS_LABEL, CMS_HEX[CMS_HEX_LEN-1:0], 8'b0
    };

    // =========================================================================
    // Cache access
    // =========================================================================
    logic [8:0] source_addr;
    logic       prefix_vld;
    logic [7:0] prefix_data;

    assign cache_len = 9'(PREFIX_LEN) + {1'b0, cms_card_info_len};
    assign source_addr = cache_rd_addr - 9'(PREFIX_LEN);
    assign cms_card_info_rd = !cms_srst && cache_rd && cache_rd_addr >= PREFIX_LEN
                           && source_addr < {1'b0, cms_card_info_len};
    assign cms_card_info_rd_addr = source_addr[7:0];

    always_ff @(posedge cms_clk) begin
        if (cms_srst) prefix_vld <= 1'b0;
        else          prefix_vld <= cache_rd && !cms_card_info_rd;
        if (cache_rd) begin
            if (cache_rd_addr < PREFIX_LEN)
                prefix_data <= PREFIX[cache_rd_addr[PREFIX_ADDR_WID-1:0]];
            else prefix_data <= 8'hff;
        end
    end

    // The consumer issues one request at a time and waits for its response.
    assign cache_rd_valid = !cms_srst && (prefix_vld || cms_card_info_rd_vld);
    assign cache_rd_data = prefix_vld ? prefix_data : cms_card_info_rd_data;

    wire cache_error = error_fetch_timeout || error_boot_timeout
                    || error_bad_axil_transaction || error_card_info_length;

    xilinx_alveo_cardinfo_lookup i_cardinfo_lookup (
        .srst        ( cms_srst ),
        .cache_valid ( cms_card_info_vld ),
        .cache_error, .cache_len,
        .cache_rd, .cache_rd_addr, .cache_rd_data, .cache_rd_valid,
        .field_if    ( card_info_if )
    );
endmodule : xilinx_alveo_usplus_cardinfo
