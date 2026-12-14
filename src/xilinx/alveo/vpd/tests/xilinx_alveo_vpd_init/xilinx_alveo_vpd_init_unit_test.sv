`include "svunit_defines.svh"
`define SVUNIT_TIMEOUT 1ms

module xilinx_alveo_vpd_init_unit_test;
    import svunit_pkg::svunit_testcase;
    import pci_vpd_verif_pkg::*;
    import xilinx_alveo_cardinfo_pkg::*;

    string name = "xilinx_alveo_vpd_init_ut";
    svunit_testcase svunit_ut;
    logic clk;
    logic srst;
    logic rebuild;
    logic provider_srst;
    logic card_info_vld;
    logic card_info_error;
    logic [8:0] card_info_len;
    logic stall_reads;
    byte card_info_mem[511];
    logic [2:0] init_done, init_error, init_timeout, init_early_read;
    logic [2:0][13:0] init_time_ms;
    pci_vpd_intf vpd_if[3](.clk(clk));
    logic [2:0] cache_rd;
    logic [2:0][8:0] cache_rd_addr;
    logic [2:0][7:0] cache_rd_data;
    logic [2:0] cache_rd_valid;
    xilinx_alveo_cardinfo_intf field_if[3](.clk(clk));
    pci_vpd_intf_agent agents[3];

    `SVUNIT_CLK_GEN(clk, 5ns);

    for (genvar g = 0; g < 3; g++) begin : g__vpd
        xilinx_alveo_cardinfo_lookup i_cardinfo_lookup (
            .srst           ( srst || provider_srst ),
            .cache_valid    ( card_info_vld ),
            .cache_error    ( card_info_error ),
            .cache_len      ( card_info_len ),
            .cache_rd       ( cache_rd[g] ),
            .cache_rd_addr  ( cache_rd_addr[g] ),
            .cache_rd_data  ( cache_rd_data[g] ),
            .cache_rd_valid ( cache_rd_valid[g] ),
            .field_if       ( field_if[g] )
        );

        xilinx_alveo_vpd_image #(
            .CLK_FREQ_HZ(4000), // Four cycles per reported ms for these tests.
            .CARD_INFO_EN(g != 0),
            .CARD_INFO_TIMEOUT_MS(g == 1 ? 8 : 10000),
            .PRODUCT_ID("Native shell"),
            .APPLICATION_ID("SmartNIC"),
            .BUILD_ID(32'h1234abcd),
            .BUILD_GIT_REPO("esnet-smartnic-hw"),
            .BUILD_GIT_HASH("01234567"),
            .BUILD_TIMESTAMP_STR("2026-11-25")
        ) DUT (
            .vpd_if(vpd_if[g]), .srst, .rebuild,
            .init_done(init_done[g]), .init_busy(), .init_error(init_error[g]),
            .init_timeout(init_timeout[g]), .init_early_read(init_early_read[g]),
            .init_time_ms(init_time_ms[g]), .init_done_mask(1'b0),
            .field_if(field_if[g])
        );
        always @(posedge clk) begin
            cache_rd_valid[g] <= !srst && !provider_srst && !stall_reads && cache_rd[g];
            if (cache_rd[g] && cache_rd_addr[g] < 511)
                cache_rd_data[g] <= card_info_mem[cache_rd_addr[g]];
            else cache_rd_data[g] <= 'x;
        end
    end

    function void build();
        svunit_ut = new(name);
        agents[0] = new("static_vpd");
        agents[0].vpd_vif = vpd_if[0];
        agents[1] = new("dynamic_vpd");
        agents[1].vpd_vif = vpd_if[1];
        agents[2] = new("boundary_vpd");
        agents[2].vpd_vif = vpd_if[2];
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
        rebuild = 0;
        provider_srst = 0;
        card_info_vld = 0;
        card_info_error = 0;
        card_info_len = 0;
        stall_reads = 0;
        foreach (card_info_mem[i]) card_info_mem[i] = 0;
        foreach (agents[i]) agents[i].idle();
        reset();
    endtask

    task teardown();
        svunit_ut.teardown();
    endtask

    task check_value(input byte value[], input string expected);
        `FAIL_UNLESS_EQUAL(value.size(), expected.len());
        if (value.size() == expected.len()) begin
            for (int i = 0; i < expected.len(); i++) begin
                `FAIL_UNLESS_EQUAL(value[i], expected.getc(i));
            end
        end
    endtask

    task check_record(input vpd_r_t records, input string key, input string expected);
        byte value[];
        value = vpd_r_get_record_value(records, key);
        check_value(value, expected);
    endtask

    task check_static(input int idx);
        vpd_t image;
        vpd_r_t records;
        vpd_resource_t product;
        byte sn[];
        byte flash_offset[];
        byte cms_offset[];
        agents[idx].read();
        `FAIL_UNLESS(agents[idx].is_valid());
        image = agents[idx].get_vpd();
        product = vpd_get_resource(image, pci_vpd_pkg::VPD_TAG_ID);
        check_value(product.value, "Native shell");
        records = vpd_parse_vpd_r(image);
        `FAIL_UNLESS(records.valid);
        `FAIL_UNLESS(records.checksum_ok);
        sn = vpd_r_get_record_value(records, "SN");
        `FAIL_UNLESS_EQUAL(sn.size(), 0);
        check_record(records, "VA", "Application   : SmartNIC");
        check_record(records, "VB", "Build ID      : 305441741");
        check_record(records, "VR", "Build git repo: esnet-smartnic-hw");
        check_record(records, "VH", "Build git hash: 01234567");
        check_record(records, "VT", "Build time    : 2026-11-25");
        flash_offset = vpd_r_get_record_value(records, "VF");
        cms_offset = vpd_r_get_record_value(records, "VC");
        `FAIL_UNLESS_EQUAL(flash_offset.size(), 0);
        `FAIL_UNLESS_EQUAL(cms_offset.size(), 0);
    endtask

    task automatic check_dynamic_value(input byte payload[], input byte expected[]);
        vpd_t image;
        vpd_r_t records;
        byte value[];
        bit found_name = 0;
        card_info_mem[0] = 8'h27;
        card_info_mem[1] = byte'(payload.size());
        foreach (payload[i]) card_info_mem[2+i] = payload[i];
        card_info_len = 9'(2 + payload.size());
        card_info_vld = 1;
        wait(init_done[2] || init_error[2]);
        `FAIL_UNLESS(init_done[2]);
        `FAIL_IF(init_error[2] || init_timeout[2]);
        agents[2].read();
        `FAIL_UNLESS(agents[2].is_valid());
        image = agents[2].get_vpd();
        records = vpd_parse_vpd_r(image);
        `FAIL_UNLESS(records.valid && records.checksum_ok);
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
        `SVTEST(static_only)
            wait(init_done[0]);
            card_info_error = 1;
            card_info_vld = 1;
            `FAIL_IF(init_error[0] || init_timeout[0] || cache_rd[0]);
            check_static(0);
            `FAIL_UNLESS(init_done[0]);
            `FAIL_IF(init_error[0] || init_timeout[0]);
        `SVTEST_END

        `SVTEST(clock_timing_and_timeout)
            repeat (3) @(negedge clk);
            `FAIL_UNLESS_EQUAL(init_time_ms[1], 0);
            @(negedge clk);
            `FAIL_UNLESS_EQUAL(init_time_ms[1], 1);
            wait(init_error[1]);
            `FAIL_UNLESS(init_timeout[1]);
            `FAIL_IF(init_done[1]);
            `FAIL_UNLESS_EQUAL(init_time_ms[1], 8);
            check_static(1);
        `SVTEST_END

        `SVTEST(provider_error)
            @(negedge clk);
            card_info_error = 1;
            wait(init_error[1]);
            `FAIL_IF(init_done[1] || init_timeout[1]);
            card_info_error = 0;
            card_info_vld = 1;
            check_static(1);
            `FAIL_UNLESS(init_error[1]);
            `FAIL_IF(init_done[1] || init_timeout[1] || cache_rd[1]);
        `SVTEST_END

        `SVTEST(stalled_provider)
            stall_reads = 1;
            card_info_vld = 1;
            card_info_len = 8;
            wait(cache_rd[1]);
            wait(init_error[1]);
            `FAIL_UNLESS(init_timeout[1]);
            check_static(1);
        `SVTEST_END

        `SVTEST(malformed_card_info)
            // A key and length claim bytes beyond the end of the buffer.
            card_info_mem[0] = 'h21;
            card_info_mem[1] = 8;
            card_info_len = 2;
            card_info_vld = 1;
            wait(init_error[1]);
            `FAIL_IF(init_timeout[1] || init_done[1]);
            check_static(1);
        `SVTEST_END

        `SVTEST(oversized_card_record)
            // This record fits its input buffer but exceeds VPD storage capacity.
            card_info_mem[0] = 'h27;
            card_info_mem[1] = 249;
            for (int i = 0; i < 249; i++) card_info_mem[2+i] = "K";
            card_info_len = 251;
            card_info_vld = 1;
            wait(init_error[2]);
            `FAIL_IF(init_timeout[2] || init_done[2]);
            check_static(2);
        `SVTEST_END

        `SVTEST(early_read_and_reset_recovery)
            byte first_byte;
            agents[1].read_byte(0, first_byte);
            `FAIL_UNLESS_EQUAL(first_byte, 'h82);
            `FAIL_UNLESS(init_early_read[1]);
            wait(init_error[1]);
            `FAIL_UNLESS(init_timeout[1]);
            reset();
            `FAIL_IF(init_done[1] || init_error[1] || init_timeout[1] || init_early_read[1]);
            card_info_error = 1;
            wait(init_error[1]);
            `FAIL_IF(init_timeout[1]);
            check_static(1);
        `SVTEST_END

        `SVTEST(card_record_beyond_byte_255)
            vpd_t image;
            vpd_r_t records;
            string expected = "Flash offset  : 0x220000";
            // Skip an unknown record whose end is beyond an eight-bit index.
            card_info_mem[0] = 8'h7e;
            card_info_mem[1] = 254;
            card_info_mem[256] = xilinx_alveo_cardinfo_pkg::CARD_INFO_KEY__FLASH_REG_OFFSET;
            card_info_mem[257] = byte'(expected.len() + 1);
            for (int i = 0; i < expected.len(); i++) card_info_mem[258+i] = expected.getc(i);
            card_info_mem[258+expected.len()] = 0;
            card_info_len = 9'(259 + expected.len());
            card_info_vld = 1;
            wait(init_done[2] || init_error[2]);
            `FAIL_UNLESS(init_done[2]);
            `FAIL_IF(init_error[2] || init_timeout[2]);
            agents[2].read();
            `FAIL_UNLESS(agents[2].is_valid());
            image = agents[2].get_vpd();
            records = vpd_parse_vpd_r(image);
            `FAIL_UNLESS(records.valid && records.checksum_ok);
            check_record(records, "VF", expected);
        `SVTEST_END

        `SVTEST(card_record_fills_variable_storage)
            vpd_t image;
            vpd_r_t records;
            byte name[];
            // PN consumes 251 bytes, leaving exactly RV + checksum + end.
            card_info_mem[0] = 8'h27;
            card_info_mem[1] = 249;
            for (int i = 0; i < 248; i++) card_info_mem[2+i] = "K";
            card_info_mem[250] = 0;
            card_info_len = 251;
            card_info_vld = 1;
            wait(init_done[2] || init_error[2]);
            `FAIL_UNLESS(init_done[2]);
            `FAIL_IF(init_error[2] || init_timeout[2]);
            agents[2].read();
            `FAIL_UNLESS(agents[2].is_valid());
            image = agents[2].get_vpd();
            records = vpd_parse_vpd_r(image);
            `FAIL_UNLESS(records.valid && records.checksum_ok);
            name = vpd_r_get_record_value(records, "PN");
            `FAIL_UNLESS_EQUAL(name.size(), 248);
            if (name.size() == 248) begin
                foreach (name[i]) begin
                    `FAIL_UNLESS_EQUAL(name[i], 8'h4b);
                end
            end
        `SVTEST_END

        `SVTEST(single_trailing_nul)
            check_dynamic_value('{"V", "8", "0", 0}, '{"V", "8", "0"});
        `SVTEST_END

        `SVTEST(multiple_trailing_nuls)
            check_dynamic_value('{"V", "8", "0", 0, 0, 0}, '{"V", "8", "0"});
        `SVTEST_END

        `SVTEST(already_length_delimited)
            check_dynamic_value('{"V", "8", "0"}, '{"V", "8", "0"});
        `SVTEST_END

        `SVTEST(all_nul_value)
            check_dynamic_value('{0, 0, 0}, '{});
        `SVTEST_END

        `SVTEST(zero_length_value)
            check_dynamic_value('{}, '{});
        `SVTEST_END

        `SVTEST(single_nul_value)
            check_dynamic_value('{0}, '{});
        `SVTEST_END

        `SVTEST(only_trailing_nuls_are_trimmed)
            // Internal NULs, spaces and non-NUL bytes are preserved.
            check_dynamic_value('{"V", 0, "8", "0", " ", 8'hff, 0},
                                '{"V", 0, "8", "0", " ", 8'hff});
        `SVTEST_END

        `SVTEST(multiple_records_keep_source_offsets)
            vpd_t image;
            vpd_r_t records;
            byte payload[] = '{8'h27, 6, "V", "8", "0", 0, 0, 0,
                               8'h21, 4, "S", "N", 0, 0};
            foreach (payload[i]) card_info_mem[i] = payload[i];
            card_info_len = 9'(payload.size());
            card_info_vld = 1;
            wait(init_done[2] || init_error[2]);
            `FAIL_UNLESS(init_done[2]);
            `FAIL_IF(init_error[2] || init_timeout[2]);
            agents[2].read();
            `FAIL_UNLESS(agents[2].is_valid());
            image = agents[2].get_vpd();
            records = vpd_parse_vpd_r(image);
            `FAIL_UNLESS(records.valid && records.checksum_ok);
            check_record(records, "PN", "V80");
            check_record(records, "SN", "SN");
        `SVTEST_END

        `SVTEST(record_fits_after_trimming)
            byte payload[] = new[255];
            byte expected[] = new[248];
            foreach (expected[i]) expected[i] = "K";
            foreach (payload[i]) payload[i] = i < 248 ? "K" : 0;
            check_dynamic_value(payload, expected);
        `SVTEST_END

        `SVTEST(stalled_field_value)
            card_info_mem[0] = 8'h27;
            card_info_mem[1] = 4;
            card_info_mem[2] = "V";
            card_info_len = 6;
            card_info_vld = 1;
            // Withhold the response to the final byte of the field.
            wait(cache_rd[2] && cache_rd_addr[2] == 5);
            @(negedge clk);
            stall_reads = 1;
            wait(init_error[2]);
            `FAIL_UNLESS(init_timeout[2]);
            `FAIL_IF(init_done[2]);
            check_static(2);
        `SVTEST_END

        `SVTEST(only_unknown_fields)
            card_info_mem[0] = 8'h7e;
            card_info_mem[1] = 0;
            card_info_len = 2;
            card_info_vld = 1;
            wait(field_if[2].rsp_valid);
            `FAIL_UNLESS_EQUAL(field_if[2].rsp_status, FIELD_ABSENT);
            `FAIL_UNLESS_EQUAL(field_if[2].rsp_len, 0);
            wait(init_done[2] || init_error[2]);
            `FAIL_UNLESS(init_done[2]);
            check_static(2);
        `SVTEST_END

        `SVTEST(first_duplicate_field_wins)
            vpd_t image;
            vpd_r_t records;
            byte payload[] = '{CARD_INFO_KEY__CARD_SN, 1, "A",
                               CARD_INFO_KEY__CARD_SN, 1, "B"};
            foreach (payload[i]) card_info_mem[i] = payload[i];
            card_info_len = 9'(payload.size());
            card_info_vld = 1;
            wait(init_done[2] || init_error[2]);
            `FAIL_UNLESS(init_done[2]);
            agents[2].read();
            image = agents[2].get_vpd();
            records = vpd_parse_vpd_r(image);
            `FAIL_UNLESS(records.valid && records.checksum_ok);
            check_record(records, "SN", "A");
        `SVTEST_END

        `SVTEST(truncated_tlv_header)
            card_info_mem[0] = CARD_INFO_KEY__CARD_SN;
            card_info_len = 1;
            card_info_vld = 1;
            wait(field_if[2].rsp_valid);
            `FAIL_UNLESS_EQUAL(field_if[2].rsp_status, FIELD_ERROR);
            `FAIL_IF(cache_rd[2]);
            wait(init_error[2] || init_done[2]);
            `FAIL_UNLESS(init_error[2]);
            `FAIL_IF(init_timeout[2]);
        `SVTEST_END

        `SVTEST(malformed_record_after_requested_field)
            byte payload[] = '{CARD_INFO_KEY__FLASH_REG_OFFSET, 2, "A", "B",
                               CARD_INFO_KEY__CARD_SN, 10, "C", "D"};
            foreach (payload[i]) card_info_mem[i] = payload[i];
            card_info_len = 9'(payload.size());
            card_info_vld = 1;
            wait(field_if[2].rsp_valid);
            `FAIL_UNLESS_EQUAL(field_if[2].rsp_status, FIELD_ERROR);
            `FAIL_UNLESS_EQUAL(field_if[2].rsp_len, 0);
            wait(init_error[2] || init_done[2]);
            `FAIL_UNLESS(init_error[2]);
            `FAIL_IF(init_timeout[2]);
            check_static(2);
        `SVTEST_END

        `SVTEST(provider_reset_during_lookup)
            stall_reads = 1;
            card_info_mem[0] = CARD_INFO_KEY__CARD_SN;
            card_info_mem[1] = 0;
            card_info_len = 2;
            card_info_vld = 1;
            wait(cache_rd[2]);
            @(negedge clk);
            provider_srst = 1;
            card_info_vld = 0;
            repeat (4) @(negedge clk);
            `FAIL_UNLESS(init_error[2]);
            `FAIL_IF(init_done[2] || init_timeout[2] || field_if[2].rsp_valid);
            check_static(2);
        `SVTEST_END

        `SVTEST(provider_reset_during_field_reply)
            byte payload[] = '{CARD_INFO_KEY__FLASH_REG_OFFSET, 3, "A", "B", "C"};
            foreach (payload[i]) card_info_mem[i] = payload[i];
            card_info_len = 9'(payload.size());
            card_info_vld = 1;
            wait(field_if[2].data_valid);
            @(negedge clk);
            provider_srst = 1;
            card_info_vld = 0;
            repeat (4) @(negedge clk);
            `FAIL_UNLESS(init_error[2]);
            `FAIL_IF(init_done[2] || init_timeout[2] || field_if[2].data_valid);
            provider_srst = 0;
            card_info_vld = 1;
            check_static(2);
            `FAIL_UNLESS(init_error[2]);
        `SVTEST_END

        `SVTEST(provider_reset_preserves_completed_image)
            vpd_t image;
            vpd_r_t records;
            check_dynamic_value('{"V", "8", "0"}, '{"V", "8", "0"});
            @(negedge clk);
            provider_srst = 1;
            card_info_vld = 0;
            repeat (4) @(negedge clk);
            `FAIL_UNLESS(init_done[2]);
            `FAIL_IF(init_error[2]);
            agents[2].read();
            image = agents[2].get_vpd();
            records = vpd_parse_vpd_r(image);
            `FAIL_UNLESS(records.valid && records.checksum_ok);
            check_record(records, "PN", "V80");
        `SVTEST_END

        `SVTEST(read_coincident_with_rebuild)
            wait(init_done[0]);
            @(negedge clk);
            rebuild = 1;
            vpd_if[0].addr = 0;
            vpd_if[0].wr_rd_n = 0;
            vpd_if[0].req = 1;
            @(negedge clk);
            `FAIL_UNLESS(vpd_if[0].rd_vld);
            `FAIL_UNLESS_EQUAL(vpd_if[0].rd_data, 8'h82);
            rebuild = 0;
            vpd_if[0].req = 0;
            wait(init_done[0]);
        `SVTEST_END

        `SVTEST(read_only_and_out_of_range)
            byte before_write, after_write;
            wait(init_done[0]);
            agents[0].read_byte(0, before_write);
            agents[0].write_byte(0, 0);
            agents[0].read_byte(0, after_write);
            `FAIL_UNLESS_EQUAL(after_write, before_write);
            agents[0].read_byte('h7fff, after_write);
            `FAIL_UNLESS_EQUAL(after_write, 8'hff);
            check_static(0);
        `SVTEST_END
    `SVUNIT_TESTS_END
endmodule
