`include "svunit_defines.svh"
`define SVUNIT_TIMEOUT 1ms

module ons_system_config_vpd_unit_test;
    import svunit_pkg::svunit_testcase;
    import pci_vpd_verif_pkg::*;

    string name = "ons_system_config_vpd_ut";
    svunit_testcase svunit_ut;

    logic clk;
    logic srst;
    logic init_done;
    logic init_error;
    logic init_early_read;
    logic [13:0] init_time_ms;
    logic init_done_mask;
    logic card_info_vld;
    logic [7:0] card_info_len;
    logic card_info_rd;
    logic [7:0] card_info_rd_addr;
    logic [7:0] card_info_rd_data;
    logic card_info_rd_vld;
    byte card_info_mem[255];
    int read_delay;
    int remaining;
    int invalid_reads;
    bit pending;
    logic [7:0] pending_addr;

    `SVUNIT_CLK_GEN(clk, 10ns);
    pci_vpd_intf vpd_if (.clk(clk));
    pci_vpd_intf_agent agent;

    system_config_vpd #(
        .PRODUCT_ID          ( "ONS shell" ),
        .APPLICATION_ID      ( "test_app" ),
        .BUILD_ID            ( 42 ),
        .BUILD_GIT_REPO      ( "test_repo" ),
        .BUILD_GIT_HASH      ( "0123abcd" ),
        .BUILD_TIMESTAMP_STR ( "2026-11-30" ),
        .FLASH_REG_OFFSET    ( 32'h220000 ),
        .CMS_REG_OFFSET      ( 32'h240000 )
    ) DUT (
        .clk,
        .srst,
        .init_done,
        .init_error,
        .init_early_read,
        .init_time_ms,
        .init_done_mask,
        .vpd_req      ( vpd_if.req ),
        .vpd_wr_rd_n  ( vpd_if.wr_rd_n ),
        .vpd_addr     ( vpd_if.addr ),
        .vpd_wr_data  ( vpd_if.wr_data ),
        .vpd_rd_data  ( vpd_if.rd_data ),
        .vpd_rd_vld   ( vpd_if.rd_vld ),
        .card_info_vld,
        .card_info_len,
        .card_info_rd,
        .card_info_rd_addr,
        .card_info_rd_data,
        .card_info_rd_vld
    );

    // Match the CMS cache's retained byte response, with optional extra latency.
    always @(posedge clk) begin
        if (srst) begin
            pending <= 0;
            card_info_rd_vld <= 0;
            invalid_reads <= 0;
        end else begin
            card_info_rd_vld <= 0;
            if (card_info_rd) begin
                if (pending) $fatal(1, "Overlapping card-info requests");
                if (!card_info_vld || card_info_rd_addr >= card_info_len)
                    invalid_reads <= invalid_reads + 1;
                pending <= 1;
                pending_addr <= card_info_rd_addr;
                remaining <= read_delay;
            end
            if (pending) begin
                if (remaining == 0) begin
                    card_info_rd_data <= card_info_mem[pending_addr];
                    card_info_rd_vld <= 1;
                    pending <= 0;
                end else remaining <= remaining - 1;
            end
        end
    end

    function void build();
        svunit_ut = new(name);
        agent = new("ons_vpd");
        agent.vpd_vif = vpd_if;
    endfunction

    task reset();
        @(negedge clk);
        srst = 1;
        repeat (4) @(negedge clk);
        srst = 0;
    endtask

    task setup();
        svunit_ut.setup();
        srst = 1;
        card_info_vld = 0;
        card_info_len = 0;
        init_done_mask = 0;
        read_delay = 0;
        foreach (card_info_mem[i]) card_info_mem[i] = 0;
        agent.idle();
        reset();
    endtask

    task teardown();
        svunit_ut.teardown();
    endtask

    task check_value(input byte value[], input string expected);
        `FAIL_UNLESS_EQUAL(value.size(), expected.len());
        if (value.size() == expected.len()) begin
            foreach (value[i]) begin
                `FAIL_UNLESS_EQUAL(value[i], expected.getc(i));
            end
        end
    endtask

    task check_record(input vpd_r_t records, input string key, input string expected);
        byte value[];
        value = vpd_r_get_record_value(records, key);
        check_value(value, expected);
    endtask

    task read_image(output vpd_r_t records);
        vpd_t image;
        vpd_resource_t product;
        agent.read();
        `FAIL_UNLESS(agent.is_valid());
        image = agent.get_vpd();
        product = vpd_get_resource(image, pci_vpd_pkg::VPD_TAG_ID);
        check_value(product.value, "ONS shell");
        records = vpd_parse_vpd_r(image);
        `FAIL_UNLESS(records.valid && records.checksum_ok);
        check_record(records, "VA", "Application   : test_app");
        check_record(records, "VB", "Build ID      : 42");
        check_record(records, "VR", "Build git repo: test_repo");
        check_record(records, "VH", "Build git hash: 0123abcd");
        check_record(records, "VT", "Build time    : 2026-11-30");
        check_record(records, "VF", "Flash offset  : 0x220000");
        check_record(records, "VC", "CMS offset    : 0x240000");
        `FAIL_UNLESS_EQUAL(invalid_reads, 0);
    endtask

    task check_static();
        vpd_r_t records;
        bit card_record;
        read_image(records);
        foreach (records.records[i]) begin
            card_record = records.records[i].name == "PN" || records.records[i].name == "SN" ||
                          records.records[i].name == "RM";
            `FAIL_IF(card_record);
        end
    endtask

    task publish();
        @(negedge clk);
        card_info_vld = 1;
        wait(init_done || init_error);
    endtask

    task automatic check_dynamic_value(input byte payload[], input byte expected[]);
        vpd_r_t records;
        byte value[];
        bit found_name = 0;
        card_info_mem[0] = 8'h27;
        card_info_mem[1] = byte'(payload.size());
        foreach (payload[i]) card_info_mem[2+i] = payload[i];
        card_info_len = 8'(2 + payload.size());
        publish();
        `FAIL_UNLESS(init_done);
        `FAIL_IF(init_error);
        read_image(records);
        foreach (records.records[i]) begin
            if (records.records[i].name == "PN") found_name = 1;
        end
        `FAIL_UNLESS(found_name);
        value = vpd_r_get_record_value(records, "PN");
        `FAIL_UNLESS_EQUAL(value.size(), expected.size());
        if (value.size() == expected.size()) begin
            foreach (expected[i]) begin
                `FAIL_UNLESS_EQUAL(value[i], expected[i]);
            end
        end
    endtask

    `SVUNIT_TESTS_BEGIN
        `SVTEST(static_before_publication)
            check_static();
            `FAIL_IF(init_done || init_error);
            `FAIL_UNLESS(init_early_read);
        `SVTEST_END

        `SVTEST(single_trailing_nul)
            check_dynamic_value('{"U", "2", "8", "0", 0}, '{"U", "2", "8", "0"});
        `SVTEST_END

        `SVTEST(multiple_trailing_nuls)
            check_dynamic_value('{"U", "2", "8", "0", 0, 0, 0}, '{"U", "2", "8", "0"});
        `SVTEST_END

        `SVTEST(already_length_delimited)
            check_dynamic_value('{"U", "2", "8", "0"}, '{"U", "2", "8", "0"});
        `SVTEST_END

        `SVTEST(all_nul_value)
            check_dynamic_value('{0, 0, 0}, '{});
        `SVTEST_END

        `SVTEST(single_nul_value)
            check_dynamic_value('{0}, '{});
        `SVTEST_END

        `SVTEST(only_trailing_nuls_are_trimmed)
            check_dynamic_value('{"U", 0, "2", "8", "0", " ", 8'hff, 0},
                                '{"U", 0, "2", "8", "0", " ", 8'hff});
        `SVTEST_END

        `SVTEST(multiple_records_keep_source_offsets)
            vpd_r_t records;
            byte payload[] = '{8'h7e, 3, 0, 0, 0,
                               8'h27, 6, "U", "2", "8", "0", 0, 0,
                               8'h21, 4, "S", "N", 0, 0,
                               8'h28, 4, "1", ".", "2", 0};
            foreach (payload[i]) card_info_mem[i] = payload[i];
            card_info_len = 8'(payload.size());
            publish();
            `FAIL_UNLESS(init_done);
            `FAIL_IF(init_error);
            read_image(records);
            check_record(records, "PN", "U280");
            check_record(records, "SN", "SN");
            check_record(records, "RM", "1.2");
        `SVTEST_END

        `SVTEST(record_fills_variable_storage)
            byte payload[] = new[121];
            byte expected[] = new[120];
            foreach (expected[i]) expected[i] = "K";
            foreach (payload[i]) payload[i] = i < 120 ? "K" : 0;
            check_dynamic_value(payload, expected);
        `SVTEST_END

        `SVTEST(record_fits_after_trimming)
            // Fill the entire 255-byte CMS cache, including its TLV header.
            byte payload[] = new[253];
            byte expected[] = new[120];
            foreach (expected[i]) expected[i] = "K";
            foreach (payload[i]) payload[i] = i < 120 ? "K" : 0;
            check_dynamic_value(payload, expected);
        `SVTEST_END

        `SVTEST(oversized_value_selects_static_image)
            card_info_mem[0] = 8'h27;
            card_info_mem[1] = 121;
            for (int i = 0; i < 121; i++) card_info_mem[2+i] = "K";
            card_info_len = 123;
            publish();
            `FAIL_UNLESS(init_error);
            `FAIL_IF(init_done);
            check_static();
        `SVTEST_END

        `SVTEST(malformed_length_selects_static_image)
            card_info_mem[0] = 8'h27;
            card_info_mem[1] = 10;
            card_info_len = 2;
            publish();
            `FAIL_UNLESS(init_error);
            `FAIL_IF(init_done);
            check_static();
        `SVTEST_END

        `SVTEST(zero_source_length_selects_static_image)
            card_info_mem[0] = 8'h27;
            card_info_mem[1] = 0;
            card_info_len = 2;
            publish();
            `FAIL_UNLESS(init_error);
            `FAIL_IF(init_done);
            check_static();
        `SVTEST_END

        `SVTEST(delayed_provider)
            read_delay = 5;
            check_dynamic_value('{"U", "2", "8", "0", 0, 0}, '{"U", "2", "8", "0"});
        `SVTEST_END

        `SVTEST(mask_selects_static_image)
            check_dynamic_value('{"U", "2", "8", "0", 0}, '{"U", "2", "8", "0"});
            @(negedge clk);
            init_done_mask = 1;
            repeat (4) @(negedge clk);
            check_static();
        `SVTEST_END

        `SVTEST(reset_reinitializes_value_length)
            check_dynamic_value('{"A", 0, 0, 0}, '{"A"});
            card_info_vld = 0;
            reset();
            check_dynamic_value('{"B", "B", "B", 0}, '{"B", "B", "B"});
        `SVTEST_END
    `SVUNIT_TESTS_END
endmodule : ons_system_config_vpd_unit_test
