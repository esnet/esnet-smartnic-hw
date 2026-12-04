`include "svunit_defines.svh"
`define SVUNIT_TIMEOUT 1ms
module xilinx_alveo_versal_card_info_unit_test;
    import svunit_pkg::svunit_testcase;
    import xilinx_alveo_versal_card_info_reg_pkg::*;

    string name = "xilinx_alveo_versal_card_info_ut";
    svunit_testcase svunit_ut;
    logic clk;
    logic srst;
    logic aresetn;
    axi4l_intf axil_if ();
    xilinx_alveo_cardinfo_intf card_info_if (.clk(clk));
    axi4l_verif_pkg::axi4l_reg_agent #() reg_agent;

    `SVUNIT_CLK_GEN(clk, 5ns);
    assign axil_if.aclk = clk;
    assign axil_if.aresetn = aresetn;

    xilinx_alveo_versal_card_info DUT (.*);

    function void build();
        svunit_ut = new(name);
        reg_agent = new("firmware", 1000, 1000);
        reg_agent.axil_vif = axil_if;
        reg_agent.set_random_aw_w_alignment(1);
    endfunction

    task setup();
        svunit_ut.setup();
        srst = 1;
        aresetn = 0;
        card_info_if.rd = 0;
        card_info_if.rd_addr = 0;
        reg_agent.idle();
        repeat (4) @(negedge clk);
        srst = 0;
        aresetn = 1;
        repeat (4) @(negedge clk);
    endtask

    task teardown();
        svunit_ut.teardown();
    endtask

    task write_reg(input int addr, input logic [31:0] value, input bit expect_error = 0);
        bit error;
        bit timeout;
        string msg;
        reg_agent._write(addr, value, error, timeout, msg);
        `FAIL_UNLESS_EQUAL(error, expect_error);
        `FAIL_UNLESS_LOG(!timeout, msg);
    endtask

    task check_reg(input int addr, input logic [31:0] expected, input bit expect_error = 0);
        bit error;
        bit timeout;
        string msg;
        logic [31:0] value;
        reg_agent._read(addr, value, error, timeout, msg);
        `FAIL_UNLESS_EQUAL(error, expect_error);
        `FAIL_UNLESS_LOG(!timeout, msg);
        if (!expect_error) begin
            `FAIL_UNLESS_EQUAL(value, expected);
        end
    endtask

    task check_byte(input int addr, input byte expected);
        @(negedge clk);
        card_info_if.rd_addr = 9'(addr);
        card_info_if.rd = 1;
        @(negedge clk);
        `FAIL_UNLESS(card_info_if.rd_vld);
        `FAIL_UNLESS_EQUAL(card_info_if.rd_data, expected);
        card_info_if.rd = 0;
        @(negedge clk);
        `FAIL_IF(card_info_if.rd_vld);
    endtask

    task wait_complete();
        for (int i = 0; i < 520; i++) begin
            @(negedge clk);
            if (!DUT.busy) return;
        end
        `FAIL_UNLESS_LOG(0, "Publication scan timed out");
    endtask

    task append_record(input byte key, input string value, inout int addr);
        reg_agent.write_byte(OFFSET_PAYLOAD[0] + addr++, key);
        reg_agent.write_byte(OFFSET_PAYLOAD[0] + addr++, byte'(value.len() + 1));
        for (int i = 0; i < value.len(); i++)
            reg_agent.write_byte(OFFSET_PAYLOAD[0] + addr++, value.getc(i));
        reg_agent.write_byte(OFFSET_PAYLOAD[0] + addr++, 0);
    endtask

    `SVUNIT_TESTS_BEGIN
        `SVTEST(reset_and_interface_identification)
            check_reg(OFFSET_IDENTIFIER, 32'h43494e46);
            check_reg(OFFSET_VERSION, 1);
            check_reg(OFFSET_CAPACITY, 511);
            check_reg(OFFSET_STATUS, 0);
            check_reg(OFFSET_LENGTH, 0);
            check_reg(OFFSET_PAYLOAD[0], 0);
            `FAIL_IF(card_info_if.vld);
            `FAIL_IF(card_info_if.error);
            `FAIL_UNLESS_EQUAL(card_info_if.len, 0);
            check_byte(0, 8'hff);
            write_reg(OFFSET_IDENTIFIER, 0, 1);
            write_reg('h300, 0, 1);
            write_reg('h1000 + OFFSET_LENGTH, 1, 1);
            check_reg('h300, 0, 1);
            check_reg('h1000 + OFFSET_STATUS, 0, 1);
            check_reg(OFFSET_COMMAND, 0, 1);
        `SVTEST_END

        `SVTEST(publish_product_revision_and_serial)
            int addr = 0;
            string product = "V80 A1";
            string serial = "V80-0123456789";
            append_record(8'h27, product, addr);
            append_record(8'h21, serial, addr);
            `FAIL_IF(card_info_if.vld);
            write_reg(OFFSET_LENGTH, addr);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_STATUS, 1);
            `FAIL_UNLESS(card_info_if.vld);
            `FAIL_UNLESS_EQUAL(card_info_if.len, addr);
            addr = 0;
            check_byte(addr++, 8'h27);
            check_byte(addr++, byte'(product.len() + 1));
            for (int i = 0; i < product.len(); i++) check_byte(addr++, product.getc(i));
            check_byte(addr++, 0);
            check_byte(addr++, 8'h21);
            check_byte(addr++, byte'(serial.len() + 1));
            for (int i = 0; i < serial.len(); i++) check_byte(addr++, serial.getc(i));
            check_byte(addr++, 0);
            check_byte(addr, 8'hff);
        `SVTEST_END

        `SVTEST(byte_strobes_and_partial_length)
            reg_agent.write_byte(OFFSET_PAYLOAD[0] + 2, 8'hcc);
            check_reg(OFFSET_PAYLOAD[0], 32'h00cc0000);
            reg_agent.write_byte(OFFSET_PAYLOAD[0], 8'haa);
            reg_agent.write_byte(OFFSET_PAYLOAD[0] + 1, 8'hbb);
            reg_agent.write_byte(OFFSET_PAYLOAD[0] + 3, 8'hdd);
            check_reg(OFFSET_PAYLOAD[0], 32'hddccbbaa);
            reg_agent.write_byte(OFFSET_LENGTH + 1, 1);
            reg_agent.write_byte(OFFSET_LENGTH, 4);
            check_reg(OFFSET_LENGTH, 260);
            reg_agent.write_byte(OFFSET_LENGTH + 1, 0);
            check_reg(OFFSET_LENGTH, 4);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_STATUS, 1);
            for (int i = 0; i < 4; i++) check_byte(i, byte'('haa + i*'h11));
        `SVTEST_END

        `SVTEST(reject_uninitialized_byte_and_retry)
            reg_agent.write_byte(OFFSET_PAYLOAD[0], 8'haa);
            reg_agent.write_byte(OFFSET_PAYLOAD[0] + 2, 8'hcc);
            write_reg(OFFSET_LENGTH, 3);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_STATUS, 4);
            `FAIL_IF(card_info_if.vld);
            `FAIL_IF(card_info_if.error);
            reg_agent.write_byte(OFFSET_PAYLOAD[0] + 1, 8'hbb);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_STATUS, 1);
            check_byte(0, 8'haa);
            check_byte(1, 8'hbb);
            check_byte(2, 8'hcc);
        `SVTEST_END

        `SVTEST(invalid_lengths_and_commands)
            write_reg(OFFSET_COMMAND, 1, 1);
            check_reg(OFFSET_STATUS, 4);
            write_reg(OFFSET_LENGTH, 512);
            write_reg(OFFSET_COMMAND, 1, 1);
            write_reg(OFFSET_LENGTH, 32'h10001);
            write_reg(OFFSET_COMMAND, 1, 1);
            write_reg(OFFSET_COMMAND, 3, 1);
            write_reg(OFFSET_COMMAND, 0);
            `FAIL_IF(card_info_if.vld);
            `FAIL_IF(card_info_if.error);
        `SVTEST_END

        `SVTEST(maximum_length_and_busy_write_protection)
            for (int i = 0; i < 128; i++) write_reg(OFFSET_PAYLOAD[0] + i*4, {byte'(4*i+3), byte'(4*i+2), byte'(4*i+1), byte'(4*i)});
            write_reg(OFFSET_LENGTH, 511);
            write_reg(OFFSET_COMMAND, 1);
            `FAIL_UNLESS(DUT.busy);
            `FAIL_IF(card_info_if.vld);
            `FAIL_UNLESS_EQUAL(card_info_if.len, 0);
            check_byte(0, 8'hff);
            write_reg(OFFSET_PAYLOAD[0], '1, 1);
            write_reg(OFFSET_LENGTH, 1, 1);
            write_reg(OFFSET_COMMAND, 2, 1);
            wait_complete();
            `FAIL_UNLESS(card_info_if.vld);
            `FAIL_UNLESS_EQUAL(card_info_if.len, 511);
            for (int i = 0; i < 511; i++) check_byte(i, byte'(i));
            check_byte(511, 8'hff);
        `SVTEST_END

        `SVTEST(publication_is_immutable_across_bus_reset)
            write_reg(OFFSET_PAYLOAD[0], 32'h12345678);
            write_reg(OFFSET_LENGTH, 4);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            write_reg(OFFSET_PAYLOAD[0], '1, 1);
            write_reg(OFFSET_LENGTH, 1, 1);
            write_reg(OFFSET_COMMAND, 1, 1);
            write_reg(OFFSET_COMMAND, 2, 1);
            @(negedge clk);
            aresetn = 0;
            repeat (8) @(negedge clk);
            aresetn = 1;
            repeat (8) @(negedge clk);
            `FAIL_UNLESS(card_info_if.vld);
            `FAIL_IF(card_info_if.error);
            check_reg(OFFSET_LENGTH, 4);
            check_reg(OFFSET_PAYLOAD[0], 32'h12345678);
            check_byte(0, 8'h78);
            check_byte(3, 8'h12);
        `SVTEST_END

        `SVTEST(bus_reset_preserves_staging_and_validation)
            for (int i = 0; i < 128; i++) write_reg(OFFSET_PAYLOAD[0] + i*4, 32'h12345678);
            write_reg(OFFSET_LENGTH, 511);
            @(negedge clk);
            aresetn = 0;
            repeat (8) @(negedge clk);
            aresetn = 1;
            repeat (8) @(negedge clk);
            check_reg(OFFSET_LENGTH, 511);
            check_reg(OFFSET_PAYLOAD[0] + 508, 32'h12345678);
            // Upper command bytes do not start or fail publication.
            reg_agent.write_byte(OFFSET_COMMAND + 1, 2);
            `FAIL_IF(DUT.busy);
            `FAIL_IF(card_info_if.error);
            write_reg(OFFSET_COMMAND, 1);
            @(negedge clk);
            aresetn = 0;
            repeat (8) @(negedge clk);
            `FAIL_UNLESS(DUT.busy);
            aresetn = 1;
            wait_complete();
            check_reg(OFFSET_STATUS, 1);
            check_byte(510, 8'h34);
        `SVTEST_END

        `SVTEST(initialization_reset_clears_publication_and_coverage)
            write_reg(OFFSET_PAYLOAD[0], '1);
            write_reg(OFFSET_LENGTH, 4);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            `FAIL_UNLESS(card_info_if.vld);
            @(negedge clk);
            srst = 1;
            repeat (4) @(negedge clk);
            srst = 0;
            `FAIL_IF(card_info_if.vld);
            `FAIL_UNLESS_EQUAL(card_info_if.len, 0);
            check_reg(OFFSET_PAYLOAD[0], 0);
            reg_agent.write_byte(OFFSET_PAYLOAD[0], 8'haa);
            write_reg(OFFSET_LENGTH, 4);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_STATUS, 4);
            write_reg(OFFSET_PAYLOAD[0], 32'h12345678);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_byte(0, 8'h78);
        `SVTEST_END

        `SVTEST(initialization_reset_aborts_validation)
            for (int i = 0; i < 128; i++) write_reg(OFFSET_PAYLOAD[0] + i*4, '1);
            write_reg(OFFSET_LENGTH, 511);
            write_reg(OFFSET_COMMAND, 1);
            `FAIL_UNLESS(DUT.busy);
            @(negedge clk);
            srst = 1;
            repeat (4) @(negedge clk);
            srst = 0;
            repeat (520) @(negedge clk);
            check_reg(OFFSET_STATUS, 0);
            `FAIL_IF(card_info_if.vld);
            `FAIL_IF(card_info_if.rd_vld);
        `SVTEST_END

        `SVTEST(terminal_failure_and_provider_reset)
            write_reg(OFFSET_COMMAND, 2);
            check_reg(OFFSET_STATUS, 8);
            `FAIL_UNLESS(card_info_if.error);
            write_reg(OFFSET_PAYLOAD[0], 0, 1);
            write_reg(OFFSET_LENGTH, 4, 1);
            write_reg(OFFSET_COMMAND, 1, 1);
            @(negedge clk);
            srst = 1;
            repeat (4) @(negedge clk);
            srst = 0;
            check_reg(OFFSET_STATUS, 0);
            `FAIL_IF(card_info_if.error);
            `FAIL_IF(card_info_if.vld);
            write_reg(OFFSET_LENGTH, 1);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_STATUS, 4);
            write_reg(OFFSET_PAYLOAD[0], 32'h12345678);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_STATUS, 1);
        `SVTEST_END
    `SVUNIT_TESTS_END
endmodule : xilinx_alveo_versal_card_info_unit_test
