package xilinx_alveo_cardinfo_pkg;
    localparam int ADDR_WID = 9;
    localparam int LEN_WID = 9;
    localparam int DATA_WID = 8;

    // TLV keys in the published card-info buffer.
    localparam logic [7:0] CARD_INFO_KEY__CARD_SN    = 8'h21;
    localparam logic [7:0] CARD_INFO_KEY__CARD_NAME  = 8'h27;
    localparam logic [7:0] CARD_INFO_KEY__SC_VERSION = 8'h28;
    localparam logic [7:0] CARD_INFO_KEY__FLASH_REG_OFFSET = 8'hf0;
    localparam logic [7:0] CARD_INFO_KEY__CMS_REG_OFFSET = 8'hf1;
endpackage : xilinx_alveo_cardinfo_pkg
