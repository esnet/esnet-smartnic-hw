`include "svunit_defines.svh"
`define SVUNIT_TIMEOUT 1ms

module xilinx_alveo_cardinfo_intf_cdc_unit_test;
    import svunit_pkg::svunit_testcase;
    import xilinx_alveo_cardinfo_pkg::*;

    string name = "xilinx_alveo_cardinfo_intf_cdc_ut";
    svunit_testcase svunit_ut;
    logic provider_clk;
    logic consumer_clk;
    logic provider_srst = 1'b1;
    logic consumer_srst = 1'b1;
    int provider_requests;

    typedef enum {IDLE, HEADER, PAYLOAD} provider_state_t;
    provider_state_t provider_state = IDLE;
    field_t active_field;
    logic [7:0] value_index;
    int delay_cycles;
    int header_delay;
    logic insert_gaps;

    localparam time PROVIDER_HALF = `PROVIDER_HALF_NS * 1ns;
    localparam time CONSUMER_HALF = `CONSUMER_HALF_NS * 1ns;
    `SVUNIT_CLK_GEN(provider_clk, PROVIDER_HALF);
    `SVUNIT_CLK_GEN(consumer_clk, CONSUMER_HALF);

    xilinx_alveo_cardinfo_intf provider_if (.clk(provider_clk));
    xilinx_alveo_cardinfo_intf consumer_if (.clk(consumer_clk));
    assign provider_if.srst = provider_srst;

    xilinx_alveo_cardinfo_intf_cdc DUT (
        .consumer_srst,
        .card_info_if_from_provider ( provider_if ),
        .card_info_if_to_consumer   ( consumer_if )
    );

    function automatic int value_len(input field_t field);
        case (field)
            FIELD_CARD_NAME: return 255;
            FIELD_CARD_SN: return 5;
            default: return 0;
        endcase
    endfunction

    function automatic field_status_t status_of(input field_t field);
        case (field)
            FIELD_FLASH_REG_OFFSET: return FIELD_ABSENT;
            FIELD_CMS_REG_OFFSET: return FIELD_ERROR;
            default: return FIELD_FOUND;
        endcase
    endfunction

    function automatic byte value_byte(input field_t field, input int index);
        return byte'(field) ^ byte'(index);
    endfunction

    assign provider_if.rsp_valid = provider_state == HEADER && delay_cycles == 0 && !provider_srst;
    assign provider_if.rsp_len = 8'(value_len(active_field));
    assign provider_if.rsp_status = status_of(active_field);
    assign provider_if.data_valid = provider_state == PAYLOAD && delay_cycles == 0 && !provider_srst;
    assign provider_if.data = value_byte(active_field, int'(value_index));

    always @(posedge provider_clk) begin
        if (provider_srst) begin
            provider_state <= IDLE;
            provider_requests <= 0;
        end else begin
            if (provider_if.req)
                `FAIL_UNLESS_EQUAL(provider_state, IDLE);
            case (provider_state)
                IDLE: if (provider_if.req) begin
                    active_field <= provider_if.req_field;
                    provider_requests <= provider_requests + 1;
                    value_index <= 0;
                    delay_cycles <= header_delay;
                    provider_state <= HEADER;
                end
                HEADER: begin
                    if (delay_cycles > 0) delay_cycles <= delay_cycles - 1;
                    else if (value_len(active_field) == 0) provider_state <= IDLE;
                    else provider_state <= PAYLOAD;
                end
                PAYLOAD: begin
                    if (delay_cycles > 0) delay_cycles <= delay_cycles - 1;
                    else if (value_index == value_len(active_field) - 1) provider_state <= IDLE;
                    else begin
                        value_index <= value_index + 1'b1;
                        delay_cycles <= insert_gaps ? 2 : 0;
                    end
                end
            endcase
        end
    end

    function void build();
        svunit_ut = new(name);
    endfunction

    task setup();
        svunit_ut.setup();
        provider_srst = 1;
        consumer_srst = 1;
        provider_if.published = 0;
        provider_if.provider_error = 0;
        provider_if.snapshot_len = 0;
        @(consumer_if.cb);
        consumer_if.cb.req <= 0;
        consumer_if.cb.req_field <= FIELD_COUNT;
        header_delay = 0;
        insert_gaps = 0;
        repeat (16) @(negedge provider_clk);
        provider_srst = 0;
        @(negedge consumer_clk);
        consumer_srst = 0;
        wait(!consumer_if.srst);
    endtask

    task teardown();
        svunit_ut.teardown();
    endtask

    task publish();
        @(negedge provider_clk);
        provider_if.snapshot_len = 9'd403;
        provider_if.published = 1;
        wait(consumer_if.published && !consumer_if.srst);
    endtask

    task request(input field_t field);
        @(consumer_if.cb);
        consumer_if.cb.req_field <= field;
        consumer_if.cb.req <= 1;
        @(consumer_if.cb);
        consumer_if.cb.req <= 0;
    endtask

    task check_reply(input field_t field);
        do @(consumer_if.cb); while (!consumer_if.cb.rsp_valid);
        `FAIL_UNLESS_EQUAL(consumer_if.cb.rsp_status, status_of(field));
        `FAIL_UNLESS_EQUAL(consumer_if.cb.rsp_len, value_len(field));
        `FAIL_IF(consumer_if.cb.data_valid);
        for (int i = 0; i < value_len(field); i++) begin
            do @(consumer_if.cb); while (!consumer_if.cb.data_valid);
            `FAIL_UNLESS_EQUAL(consumer_if.cb.data, value_byte(field, i));
            `FAIL_IF(consumer_if.cb.rsp_valid);
        end
    endtask

    `SVUNIT_TESTS_BEGIN
        `SVTEST(coherent_publication)
            publish();
            `FAIL_UNLESS_EQUAL(consumer_if.snapshot_len, 403);
            `FAIL_IF(consumer_if.provider_error);
        `SVTEST_END

        `SVTEST(terminal_provider_error)
            @(negedge provider_clk);
            provider_if.provider_error = 1;
            wait(consumer_if.provider_error);
            `FAIL_IF(consumer_if.published);
            `FAIL_UNLESS_EQUAL(consumer_if.snapshot_len, 0);
        `SVTEST_END

        `SVTEST(maximum_reply_and_consecutive_requests)
            publish();
            request(FIELD_CARD_NAME);
            check_reply(FIELD_CARD_NAME);
            insert_gaps = 1;
            request(FIELD_CARD_SN);
            check_reply(FIELD_CARD_SN);
            `FAIL_UNLESS_EQUAL(provider_requests, 2);
        `SVTEST_END

        `SVTEST(header_only_replies)
            publish();
            request(FIELD_FLASH_REG_OFFSET);
            check_reply(FIELD_FLASH_REG_OFFSET);
            request(FIELD_SC_VERSION);
            check_reply(FIELD_SC_VERSION);
            request(FIELD_CMS_REG_OFFSET);
            check_reply(FIELD_CMS_REG_OFFSET);
            repeat (24) begin
                @(consumer_if.cb);
                `FAIL_IF(consumer_if.cb.rsp_valid || consumer_if.cb.data_valid);
            end
        `SVTEST_END

        `SVTEST(consumer_reset_drains_in_flight_reply)
            publish();
            header_delay = 160;
            request(FIELD_CARD_NAME);
            wait(provider_state == HEADER);
            @(negedge consumer_clk);
            consumer_srst = 1;
            repeat (16) @(negedge consumer_clk);
            consumer_srst = 0;
            wait(!consumer_if.srst && consumer_if.published);
            header_delay = 0;
            request(FIELD_CARD_SN);
            check_reply(FIELD_CARD_SN);
            `FAIL_UNLESS_EQUAL(provider_requests, 2);
        `SVTEST_END

        `SVTEST(consumer_reset_interrupts_forwarding)
            publish();
            request(FIELD_CARD_NAME);
            wait(consumer_if.data_valid);
            @(negedge consumer_clk);
            consumer_srst = 1;
            repeat (16) @(negedge consumer_clk);
            consumer_srst = 0;
            wait(!consumer_if.srst && consumer_if.published);
            request(FIELD_CARD_SN);
            check_reply(FIELD_CARD_SN);
            `FAIL_UNLESS_EQUAL(provider_requests, 2);
        `SVTEST_END

        `SVTEST(provider_reset_aborts_capture)
            publish();
            request(FIELD_CARD_NAME);
            wait(provider_if.data_valid);
            @(negedge provider_clk);
            provider_srst = 1;
            provider_if.published = 0;
            provider_if.snapshot_len = 0;
            repeat (16) @(negedge provider_clk);
            provider_srst = 0;
            wait(!consumer_if.srst);
            publish();
            request(FIELD_CARD_SN);
            check_reply(FIELD_CARD_SN);
            `FAIL_UNLESS_EQUAL(provider_requests, 1);
        `SVTEST_END
    `SVUNIT_TESTS_END
endmodule
