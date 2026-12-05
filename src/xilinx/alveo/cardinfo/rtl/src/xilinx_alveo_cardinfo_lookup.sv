// Index the TLV headers once per publication and stream fields on request.
// Both interfaces use the same clock. Only the byte-cache side crosses domains.
module xilinx_alveo_cardinfo_lookup (
    xilinx_alveo_cardinfo_cache_intf.consumer cache_if,
    xilinx_alveo_cardinfo_intf.provider field_if
);
    import xilinx_alveo_cardinfo_pkg::*;

    typedef enum logic [3:0] {
        IDLE, SCAN_HEADER, READ_KEY, WAIT_KEY, READ_LEN, WAIT_LEN,
        REPLY, READ_VALUE, WAIT_VALUE
    } state_t;

    function automatic field_t decode_key(input logic [7:0] key);
        case (key)
            CARD_INFO_KEY__FLASH_REG_OFFSET: return FIELD_FLASH_REG_OFFSET;
            CARD_INFO_KEY__CMS_REG_OFFSET:   return FIELD_CMS_REG_OFFSET;
            CARD_INFO_KEY__CARD_NAME:        return FIELD_CARD_NAME;
            CARD_INFO_KEY__CARD_SN:          return FIELD_CARD_SN;
            CARD_INFO_KEY__SC_VERSION:       return FIELD_SC_VERSION;
            default:                         return FIELD_COUNT;
        endcase
    endfunction

    state_t state = IDLE;
    field_t requested_field;
    field_t scanned_field;
    logic indexed = 1'b0;
    logic malformed = 1'b0;
    logic [FIELD_COUNT-1:0] present = '0;
    logic [ADDR_WID-1:0] offsets [FIELD_COUNT];
    logic [7:0] lengths [FIELD_COUNT];

    logic [ADDR_WID-1:0] address;
    logic [7:0] bytes_left;
    // The candidate end can exceed the entire cache. Keep the carry bit.
    wire [ADDR_WID:0] next_offset = {1'b0, address} + 1'b1 + cache_if.rd_data;

    assign field_if.srst = cache_if.srst;
    assign field_if.snapshot_len = cache_if.len;
    assign field_if.published = cache_if.vld && !cache_if.srst;
    assign field_if.provider_error = cache_if.error && !cache_if.srst;
    assign field_if.rsp_valid = state == REPLY && !cache_if.srst;
    assign field_if.data_valid = state == WAIT_VALUE && cache_if.rd_vld && !cache_if.srst;
    assign field_if.data = cache_if.rd_data;

    assign cache_if.rd = !cache_if.srst &&
                        (state == READ_KEY || state == READ_LEN || state == READ_VALUE);
    assign cache_if.rd_addr = address;

    always_comb begin
        field_if.rsp_status = FIELD_ERROR;
        field_if.rsp_len = '0;
        if (indexed && !malformed && requested_field < FIELD_COUNT) begin
            if (present[requested_field]) begin
                field_if.rsp_status = FIELD_FOUND;
                field_if.rsp_len = lengths[requested_field];
            end else begin
                field_if.rsp_status = FIELD_ABSENT;
            end
        end
    end

    always_ff @(posedge field_if.clk) begin
        if (cache_if.srst) begin
            state <= IDLE;
            indexed <= 1'b0;
            malformed <= 1'b0;
            present <= '0;
        end else begin
            case (state)
                IDLE: if (field_if.req && field_if.published) begin
                    requested_field <= field_if.req_field;
                    address <= '0;
                    if (indexed) state <= REPLY;
                    else         state <= SCAN_HEADER;
                end
                SCAN_HEADER: begin
                    if (address == cache_if.len) begin
                        indexed <= 1'b1;
                        state <= REPLY;
                    end else if ({1'b0, address} + 1'b1 >= {1'b0, cache_if.len}) begin
                        indexed <= 1'b1;
                        malformed <= 1'b1;
                        state <= REPLY;
                    end else begin
                        state <= READ_KEY;
                    end
                end
                READ_KEY: state <= WAIT_KEY;
                WAIT_KEY: if (cache_if.rd_vld) begin
                    scanned_field <= decode_key(cache_if.rd_data);
                    address <= address + 1'b1;
                    state <= READ_LEN;
                end
                READ_LEN: state <= WAIT_LEN;
                WAIT_LEN: if (cache_if.rd_vld) begin
                    if (next_offset > {1'b0, cache_if.len}) begin
                        indexed <= 1'b1;
                        malformed <= 1'b1;
                        state <= REPLY;
                    end else begin
                        if (scanned_field < FIELD_COUNT && !present[scanned_field]) begin
                            present[scanned_field] <= 1'b1;
                            offsets[scanned_field] <= address + 1'b1;
                            lengths[scanned_field] <= cache_if.rd_data;
                        end
                        address <= next_offset[ADDR_WID-1:0];
                        state <= SCAN_HEADER;
                    end
                end
                REPLY: begin
                    if (field_if.rsp_len != 0) begin
                        address <= offsets[requested_field];
                        bytes_left <= field_if.rsp_len;
                        state <= READ_VALUE;
                    end else begin
                        state <= IDLE;
                    end
                end
                READ_VALUE: state <= WAIT_VALUE;
                WAIT_VALUE: if (cache_if.rd_vld) begin
                    if (bytes_left == 1) begin
                        state <= IDLE;
                    end else begin
                        address <= address + 1'b1;
                        bytes_left <= bytes_left - 1'b1;
                        state <= READ_VALUE;
                    end
                end
            endcase
        end
    end
endmodule : xilinx_alveo_cardinfo_lookup
