// Firmware-written card-info cache; publication is immutable until srst.
module xilinx_alveo_versal_cardinfo (
    input  logic                          srst,
    axi4l_intf.peripheral                 axil_if,
    axi4l_intf.peripheral                 axil_cardinfo,
    xilinx_alveo_cardinfo_intf.provider   card_info_if
);
    import axi4l_pkg::*;
    import xilinx_alveo_versal_card_info_reg_pkg::*;
    import xilinx_alveo_cardinfo_pkg::cardinfo_data_t;

    // =========================================================================
    // AXI-Lite access
    // =========================================================================
    localparam int ADDR_WID = axil_if.ADDR_WID;
    localparam int CACHE_ADDR_WID = xilinx_alveo_cardinfo_pkg::ADDR_WID;
    localparam int CACHE_LEN_WID = xilinx_alveo_cardinfo_pkg::LEN_WID;
    localparam int WORDS = $size(OFFSET_PAYLOAD);
    localparam int WORD_IDX_WID = $clog2(WORDS);
    localparam cardinfo_data_t COMMAND_PUBLISH = 8'd1;
    localparam cardinfo_data_t COMMAND_FAIL = 8'd2;

    logic clk;
    logic bus_srst;
    logic wr;
    logic [ADDR_WID-1:0] wr_addr;
    logic [31:0] wr_data;
    logic [3:0] wr_strb;
    resp_t wr_resp;
    resp_t wr_resp_q;
    logic wr_ack;
    logic rd;
    logic [ADDR_WID-1:0] rd_addr;
    logic [31:0] rd_data;
    resp_t rd_resp;
    resp_t rd_resp_q;
    logic [31:0] rd_data_q;
    logic rd_ack;
    logic [ADDR_WID-1:0] wr_word_addr;
    logic [ADDR_WID-1:0] rd_word_addr;

    initial begin
        std_pkg::param_check_gt(ADDR_WID, CACHE_ADDR_WID, "ADDR_WID");
        std_pkg::param_check(axi4l_pkg::get_axi4l_bus_width_in_bytes(axil_if.BUS_WIDTH), 4, "AXI-Lite bytes");
    end

    axi4l_peripheral #(
        .ADDR_WID ( ADDR_WID )
    ) i_axi4l_peripheral (
        .axi4l_if ( axil_if ),
        .clk,
        .srst ( bus_srst ),
        .wr,
        .wr_addr,
        .wr_data,
        .wr_strb,
        .wr_ack,
        .wr_resp ( wr_resp_q ),
        .rd,
        .rd_addr,
        .rd_data ( rd_data_q ),
        .rd_ack,
        .rd_resp ( rd_resp_q )
    );

    always_ff @(posedge clk) begin
        if (bus_srst) begin
            wr_ack <= 1'b0;
            rd_ack <= 1'b0;
        end else begin
            wr_ack <= wr;
            rd_ack <= rd;
        end
        if (wr) wr_resp_q <= wr_resp;
        if (rd) begin
            rd_resp_q <= rd_resp;
            rd_data_q <= rd_data;
        end
    end

    assign wr_word_addr = {wr_addr[ADDR_WID-1:2], 2'b00};
    assign rd_word_addr = {rd_addr[ADDR_WID-1:2], 2'b00};

    // =========================================================================
    // Staging storage and publication state
    // =========================================================================
    logic [31:0] payload [WORDS];
    logic [WORDS-1:0][3:0] written;
    logic [31:0] length;
    logic valid;
    logic busy;
    logic rejected;
    logic failed;
    logic [CACHE_ADDR_WID-1:0] check_addr;
    logic [CACHE_LEN_WID-1:0] published_length;
    logic locked;
    logic payload_wr;
    logic payload_rd;
    logic [WORD_IDX_WID-1:0] wr_word;
    logic [WORD_IDX_WID-1:0] rd_word;
    wire cardinfo_data_t command = wr_data[$bits(cardinfo_data_t)-1:0];

    assign wr_word = WORD_IDX_WID'((wr_word_addr - OFFSET_PAYLOAD[0]) >> 2);
    assign rd_word = WORD_IDX_WID'((rd_word_addr - OFFSET_PAYLOAD[0]) >> 2);

    assign locked = valid || busy || failed;
    assign payload_wr = wr_word_addr >= OFFSET_PAYLOAD[0]
                     && wr_word_addr < OFFSET_PAYLOAD[0] + WORDS*4;
    assign payload_rd = rd_word_addr >= OFFSET_PAYLOAD[0]
                     && rd_word_addr < OFFSET_PAYLOAD[0] + WORDS*4;

    always_comb begin
        wr_resp = RESP_OKAY;
        if (wr_word_addr == OFFSET_LENGTH || payload_wr) begin
            if (|wr_strb && locked) wr_resp = RESP_SLVERR;
        end else if (wr_word_addr == OFFSET_COMMAND) begin
            if (wr_strb[0] && command != 0) begin
                if (locked) wr_resp = RESP_SLVERR;
                else if (command == COMMAND_PUBLISH) begin
                    if (length == 0 || length > INIT_CAPACITY) wr_resp = RESP_SLVERR;
                end else if (command != COMMAND_FAIL) wr_resp = RESP_SLVERR;
            end
        end else wr_resp = RESP_SLVERR;
    end

    // Payload bits need no reset: the coverage map prevents publishing old data.
    always_ff @(posedge clk) begin
        if (!srst && !bus_srst && wr && wr_resp == RESP_OKAY && payload_wr) begin
            for (int lane = 0; lane < 4; lane++) begin
                if (wr_strb[lane])
                    payload[wr_word][lane*8 +: 8] <= wr_data[lane*8 +: 8];
            end
        end
    end

    always_ff @(posedge clk) begin
        if (srst) begin
            written <= '0;
            length <= '0;
            valid <= 1'b0;
            busy <= 1'b0;
            rejected <= 1'b0;
            failed <= 1'b0;
            check_addr <= '0;
            published_length <= '0;
        end else begin
            if (!bus_srst && wr) begin
                if (wr_word_addr == OFFSET_COMMAND && wr_strb[0] && command != 0
                    && wr_resp != RESP_OKAY) rejected <= 1'b1;
                if (wr_resp == RESP_OKAY) begin
                    if (payload_wr) begin
                        for (int lane = 0; lane < 4; lane++) begin
                            if (wr_strb[lane]) written[wr_word][lane] <= 1'b1;
                        end
                    end else if (wr_word_addr == OFFSET_LENGTH) begin
                        for (int lane = 0; lane < 4; lane++) begin
                            if (wr_strb[lane]) length[lane*8 +: 8] <= wr_data[lane*8 +: 8];
                        end
                    end else if (wr_word_addr == OFFSET_COMMAND && wr_strb[0]) begin
                        if (command == COMMAND_PUBLISH) begin
                            busy <= 1'b1;
                            rejected <= 1'b0;
                            check_addr <= '0;
                        end else if (command == COMMAND_FAIL) failed <= 1'b1;
                    end
                end
            end
            // Scan one byte per cycle; writes are blocked throughout validation.
            if (busy) begin
                if (!written[check_addr[2 +: WORD_IDX_WID]][check_addr[1:0]]) begin
                    busy <= 1'b0;
                    rejected <= 1'b1;
                end else if (32'(check_addr) + 1 == length) begin
                    busy <= 1'b0;
                    valid <= 1'b1;
                    published_length <= length[CACHE_LEN_WID-1:0];
                end else check_addr <= check_addr + 1'b1;
            end
        end
    end

    // =========================================================================
    // Firmware readback
    // =========================================================================
    always_comb begin
        rd_resp = RESP_OKAY;
        rd_data = '0;
        case (rd_word_addr)
            OFFSET_IDENTIFIER: rd_data = INIT_IDENTIFIER;
            OFFSET_VERSION: rd_data = INIT_VERSION;
            OFFSET_CAPACITY: rd_data = INIT_CAPACITY;
            OFFSET_STATUS: rd_data = {28'b0, failed, rejected, busy, valid};
            OFFSET_LENGTH: rd_data = length;
            default: begin
                if (payload_rd) begin
                    for (int lane = 0; lane < 4; lane++) begin
                        if (written[rd_word][lane])
                            rd_data[lane*8 +: 8] = payload[rd_word][lane*8 +: 8];
                    end
                end else rd_resp = RESP_SLVERR;
            end
        endcase
    end

    // =========================================================================
    // Host diagnostics in the provider clock domain
    // =========================================================================
    axi4l_intf axil_host_regs ();
    cardinfo_reg_intf host_regs ();
    logic clear_lookup_error_write;
    logic lookup_error;

    axi4l_intf_cdc i_axil_cdc__host (
        .axi4l_if_from_controller ( axil_cardinfo ),
        .clk_to_peripheral        ( clk ),
        .axi4l_if_to_peripheral   ( axil_host_regs )
    );

    cardinfo_reg_blk i_cardinfo_reg_blk (
        .axil_if    ( axil_host_regs ),
        .reg_blk_if ( host_regs )
    );

    assign host_regs.status_nxt_v = 1'b1;
    assign host_regs.status_nxt = '{
        valid: valid,
        busy: busy,
        rejected: rejected,
        failed: failed,
        lookup_error: lookup_error,
        length: published_length
    };

    // The register block allows one outstanding write. Qualify the command
    // event with the bit and low-byte strobe of that write.
    always_ff @(posedge clk) begin
        if (!axil_host_regs.aresetn) clear_lookup_error_write <= 1'b0;
        else if (axil_host_regs.wvalid && axil_host_regs.wready)
            clear_lookup_error_write <= axil_host_regs.wstrb[0] && axil_host_regs.wdata[0];
    end

    always_ff @(posedge clk) begin
        if (srst) lookup_error <= 1'b0;
        else if (card_info_if.rsp_valid &&
                 card_info_if.rsp_status == xilinx_alveo_cardinfo_pkg::FIELD_ERROR)
            lookup_error <= 1'b1;
        else if (axil_host_regs.aresetn && host_regs.command_wr_evt && clear_lookup_error_write)
            lookup_error <= 1'b0;
    end

    // =========================================================================
    // Read-only card-info provider
    // =========================================================================
    logic cache_rd;
    logic [CACHE_ADDR_WID-1:0] cache_rd_addr;
    cardinfo_data_t cache_rd_data;
    logic cache_rd_valid;

    xilinx_alveo_cardinfo_lookup i_cardinfo_lookup (
        .srst,
        .cache_valid ( valid ),
        .cache_error ( failed ),
        .cache_len   ( published_length ),
        .cache_rd, .cache_rd_addr, .cache_rd_data, .cache_rd_valid,
        .field_if    ( card_info_if )
    );

    always_ff @(posedge clk) begin
        if (srst) cache_rd_valid <= 1'b0;
        else      cache_rd_valid <= cache_rd;
        if (cache_rd) begin
            if (!srst && valid && cache_rd_addr < published_length)
                cache_rd_data <= payload[cache_rd_addr[2 +: WORD_IDX_WID]][cache_rd_addr[1:0]*8 +: 8];
            else cache_rd_data <= '1;
        end
    end

endmodule : xilinx_alveo_versal_cardinfo
