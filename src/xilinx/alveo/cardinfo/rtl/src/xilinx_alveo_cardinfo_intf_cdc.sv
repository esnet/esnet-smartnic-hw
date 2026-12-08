// Cross one field request and its reply between independent clock domains.
module xilinx_alveo_cardinfo_intf_cdc (
    input logic consumer_srst,
    xilinx_alveo_cardinfo_intf.consumer card_info_if_from_provider,
    xilinx_alveo_cardinfo_intf.provider card_info_if_to_consumer
);
    import xilinx_alveo_cardinfo_pkg::*;

    typedef struct packed {
        field_status_t status;
        cardinfo_data_t value; // Field length in the header beat, data in value beats.
    } response_beat_t;

    wire provider_clk = card_info_if_from_provider.clk;
    wire consumer_clk = card_info_if_to_consumer.clk;
    wire provider_srst = card_info_if_from_provider.srst;
    logic provider_reset = 1'b1;
    logic consumer_reset = 1'b1;
    logic provider_srst__consumer_clk;
    logic consumer_srst__provider_clk;

    sync_reset #(.INPUT_ACTIVE_HIGH(1)) i_sync_reset__provider (
        .clk_in(provider_clk), .rst_in(provider_srst),
        .clk_out(consumer_clk), .rst_out(provider_srst__consumer_clk)
    );
    sync_reset #(.INPUT_ACTIVE_HIGH(1)) i_sync_reset__consumer (
        .clk_in(consumer_clk), .rst_in(consumer_srst),
        .clk_out(provider_clk), .rst_out(consumer_srst__provider_clk)
    );

    always_ff @(posedge provider_clk)
        provider_reset <= provider_srst || consumer_srst__provider_clk;
    always_ff @(posedge consumer_clk)
        consumer_reset <= consumer_srst || provider_srst__consumer_clk;

    assign card_info_if_to_consumer.srst = consumer_reset;

    sync_bus_sampled #(.DATA_WID(LEN_WID + 2), .RST_VALUE('0)) i_sync_bus_sampled__status (
        .clk_in(provider_clk), .rst_in(provider_reset),
        .data_in({card_info_if_from_provider.published,
                  card_info_if_from_provider.provider_error,
                  card_info_if_from_provider.snapshot_len}),
        .clk_out(consumer_clk), .rst_out(consumer_reset),
        .data_out({card_info_if_to_consumer.published,
                   card_info_if_to_consumer.provider_error,
                   card_info_if_to_consumer.snapshot_len})
    );

    // Hold a consumer request until the mailbox accepts it.
    logic request_pending;
    logic request_sent;
    field_t request_field;
    logic [$bits(field_t)-1:0] incoming_field;
    logic request_ready;
    logic request_ack;
    logic response_ack;
    logic waiting_header;
    field_len_t consumer_bytes_left;
    response_beat_t consumer_beat;
    wire response_valid = !consumer_reset && request_pending && request_sent && response_ack;

    always_ff @(posedge consumer_clk) begin
        if (consumer_reset) begin
            request_pending <= 1'b0;
            request_sent <= 1'b0;
            waiting_header <= 1'b0;
        end else begin
            if (card_info_if_to_consumer.req && !request_pending) begin
                request_pending <= 1'b1;
                request_sent <= 1'b0;
                request_field <= card_info_if_to_consumer.req_field;
                waiting_header <= 1'b1;
            end
            if (request_pending && !request_sent && request_ready) request_sent <= 1'b1;
            if (response_valid) begin
                if (waiting_header) begin
                    waiting_header <= 1'b0;
                    consumer_bytes_left <= consumer_beat.value;
                    if (consumer_beat.status != FIELD_FOUND || consumer_beat.value == 0)
                        request_pending <= 1'b0;
                end else begin
                    consumer_bytes_left <= consumer_bytes_left - 1'b1;
                    if (consumer_bytes_left == 1) request_pending <= 1'b0;
                end
            end
        end
    end

    sync_bus #(.DATA_WID($bits(field_t)), .RST_VALUE('0)) i_sync_bus__request (
        .clk_in(consumer_clk), .rst_in(consumer_reset),
        .rdy_in(request_ready), .req_in(request_pending && !request_sent),
        .data_in(request_field),
        .clk_out(provider_clk), .rst_out(provider_reset),
        .ack_out(request_ack), .data_out(incoming_field)
    );

    assign card_info_if_to_consumer.rsp_valid = response_valid && waiting_header;
    assign card_info_if_to_consumer.rsp_status = consumer_beat.status;
    assign card_info_if_to_consumer.rsp_len = consumer_beat.value;
    assign card_info_if_to_consumer.data_valid = response_valid && !waiting_header;
    assign card_info_if_to_consumer.data = consumer_beat.value;

    // A provider can deliver every byte on consecutive cycles. Capture a
    // complete reply before forwarding it through the response mailbox.
    typedef enum logic [2:0] {
        IDLE, WAIT_HEADER, CAPTURE, SEND_HEADER, LOAD_BYTE, SEND_BYTE
    } provider_state_t;
    provider_state_t state = IDLE;
    logic request_queued;
    field_t queued_field;
    logic discard_response = 1'b0;
    field_status_t reply_status;
    field_len_t reply_len;
    field_len_t capture_index;
    field_len_t send_index;
    cardinfo_data_t payload [FIELD_BUFFER_DEPTH];
    cardinfo_data_t payload_byte;
    logic response_ready;
    wire dispatch = state == IDLE && request_queued && !provider_reset && !provider_srst;

    assign card_info_if_from_provider.req = dispatch;
    assign card_info_if_from_provider.req_field = queued_field;

    always_ff @(posedge provider_clk) begin
        if (provider_reset || provider_srst) begin
            request_queued <= 1'b0;
        end else begin
            if (dispatch) request_queued <= 1'b0;
            if (request_ack) begin
                request_queued <= 1'b1;
                queued_field <= field_t'(incoming_field);
            end
        end

        if (provider_srst) begin
            state <= IDLE;
            discard_response <= 1'b0;
        end else begin
            // Consumer reset does not reset the provider. Drain its old reply
            // before dispatching a request from the new consumer generation.
            if (provider_reset && (state == WAIT_HEADER || state == CAPTURE))
                discard_response <= 1'b1;
            case (state)
                IDLE: if (dispatch) begin
                    discard_response <= 1'b0;
                    state <= WAIT_HEADER;
                end
                WAIT_HEADER: if (card_info_if_from_provider.rsp_valid) begin
                    reply_status <= card_info_if_from_provider.rsp_status;
                    reply_len <= card_info_if_from_provider.rsp_len;
                    capture_index <= '0;
                    if (card_info_if_from_provider.rsp_status == FIELD_FOUND &&
                        card_info_if_from_provider.rsp_len != 0)
                        state <= CAPTURE;
                    else if (provider_reset || discard_response) state <= IDLE;
                    else                                         state <= SEND_HEADER;
                end
                CAPTURE: if (card_info_if_from_provider.data_valid) begin
                    capture_index <= capture_index + 1'b1;
                    if (capture_index == reply_len - 1'b1) begin
                        if (provider_reset || discard_response) state <= IDLE;
                        else                                    state <= SEND_HEADER;
                    end
                end
                SEND_HEADER: begin
                    if (provider_reset) state <= IDLE;
                    else if (response_ready) begin
                        send_index <= '0;
                        if (reply_status == FIELD_FOUND && reply_len != 0) state <= LOAD_BYTE;
                        else                                               state <= IDLE;
                    end
                end
                LOAD_BYTE: begin
                    if (provider_reset) state <= IDLE;
                    else                state <= SEND_BYTE;
                end
                SEND_BYTE: begin
                    if (provider_reset) state <= IDLE;
                    else if (response_ready) begin
                        send_index <= send_index + 1'b1;
                        if (send_index == reply_len - 1'b1) state <= IDLE;
                        else                                state <= LOAD_BYTE;
                    end
                end
            endcase
        end
    end

    always_ff @(posedge provider_clk) begin
        if (state == CAPTURE && card_info_if_from_provider.data_valid)
            payload[capture_index] <= card_info_if_from_provider.data;
        if (state == LOAD_BYTE) payload_byte <= payload[send_index];
    end

    sync_bus #(.DATA_WID($bits(response_beat_t)), .RST_VALUE('0)) i_sync_bus__response (
        .clk_in(provider_clk), .rst_in(provider_reset),
        .rdy_in(response_ready), .req_in(state == SEND_HEADER || state == SEND_BYTE),
        .data_in(state == SEND_HEADER ? {reply_status, reply_len} : {field_status_t'('0), payload_byte}),
        .clk_out(consumer_clk), .rst_out(consumer_reset),
        .ack_out(response_ack), .data_out(consumer_beat)
    );
endmodule : xilinx_alveo_cardinfo_intf_cdc
