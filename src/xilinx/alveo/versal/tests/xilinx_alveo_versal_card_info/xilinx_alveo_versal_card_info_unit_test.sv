`include "svunit_defines.svh"
`define SVUNIT_TIMEOUT 1ms
module xilinx_alveo_versal_card_info_unit_test;
    import svunit_pkg::svunit_testcase;
    import xilinx_alveo_cardinfo_pkg::*;
    import xilinx_alveo_versal_card_info_reg_pkg::*;

    string name = "xilinx_alveo_versal_card_info_ut";
    svunit_testcase svunit_ut;
    logic clk;
    logic srst;
    logic aresetn;
    logic host_clk;
    logic host_aresetn;
    localparam int HOST_STATUS = 'h4000 + cardinfo_reg_pkg::OFFSET_STATUS;
    localparam int HOST_COMMAND = 'h4000 + cardinfo_reg_pkg::OFFSET_COMMAND;
    axi4l_intf axil_if ();
    xilinx_alveo_cardinfo_intf card_info_if (.clk(clk));
    axi4l_verif_pkg::axi4l_reg_agent #() reg_agent;
    axi4l_verif_pkg::axi4l_reg_agent #() host_agent;
    axi4l_intf axil_host ();
    axi4l_intf axil_cardinfo ();
    axi4l_intf axil_unused [3] ();

    `SVUNIT_CLK_GEN(clk, 5ns);
    `SVUNIT_CLK_GEN(host_clk, 3ns);
    assign axil_host.aclk = host_clk;
    assign axil_host.aresetn = host_aresetn;
    assign axil_if.aclk = clk;
    assign axil_if.aresetn = aresetn;

    xilinx_alveo_versal_decoder i_hw_decoder (
        .axil_if          ( axil_host ),
        .qdma_axil_if     ( axil_unused[0] ),
        .cardinfo_axil_if ( axil_cardinfo ),
        .dcmac0_axil_if   ( axil_unused[1] ),
        .dcmac1_axil_if   ( axil_unused[2] )
    );
    for (genvar i = 0; i < 3; i++) begin : g_term
        axi4l_intf_peripheral_term i_term (.axi4l_if(axil_unused[i]));
    end
    xilinx_alveo_versal_cardinfo DUT (.*);

    function void build();
        svunit_ut = new(name);
        reg_agent = new("firmware", 1000, 1000);
        reg_agent.axil_vif = axil_if;
        reg_agent.set_random_aw_w_alignment(1);
        host_agent = new("host", 1000, 1000);
        host_agent.axil_vif = axil_host;
        host_agent.set_random_aw_w_alignment(1);
    endfunction

    task setup();
        svunit_ut.setup();
        srst = 1;
        aresetn = 0;
        host_aresetn = 0;
        @(card_info_if.cb);
        card_info_if.cb.req <= 0;
        card_info_if.cb.req_field <= FIELD_COUNT;
        reg_agent.idle();
        host_agent.idle();
        repeat (4) @(negedge clk);
        srst = 0;
        aresetn = 1;
        host_aresetn = 1;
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

    task check_field(input field_t field, input string expected,
                     input field_status_t status = FIELD_FOUND);
        @(card_info_if.cb);
        card_info_if.cb.req_field <= field;
        card_info_if.cb.req <= 1;
        @(card_info_if.cb);
        card_info_if.cb.req <= 0;
        do @(card_info_if.cb); while (!card_info_if.cb.rsp_valid);
        `FAIL_UNLESS_EQUAL(card_info_if.cb.rsp_status, status);
        `FAIL_UNLESS_EQUAL(card_info_if.cb.rsp_len, status == FIELD_FOUND ? expected.len() + 1 : 0);
        if (status == FIELD_FOUND) begin
            for (int i = 0; i <= expected.len(); i++) begin
                do @(card_info_if.cb); while (!card_info_if.cb.data_valid);
                `FAIL_UNLESS_EQUAL(card_info_if.cb.data, i < expected.len() ? expected.getc(i) : 0);
            end
        end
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
            `FAIL_IF(card_info_if.published);
            `FAIL_IF(card_info_if.provider_error);
            `FAIL_UNLESS_EQUAL(card_info_if.snapshot_len, 0);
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
            `FAIL_IF(card_info_if.published);
            write_reg(OFFSET_LENGTH, addr);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_STATUS, 1);
            `FAIL_UNLESS(card_info_if.published);
            `FAIL_UNLESS_EQUAL(card_info_if.snapshot_len, addr);
            check_field(FIELD_CARD_NAME, product);
            check_field(FIELD_CARD_SN, serial);
            check_field(FIELD_SC_VERSION, "", FIELD_ABSENT);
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
            check_reg(OFFSET_PAYLOAD[0], 32'hddccbbaa);
        `SVTEST_END

        `SVTEST(reject_uninitialized_byte_and_retry)
            cardinfo_reg_pkg::reg_status_t host_status;
            reg_agent.write_byte(OFFSET_PAYLOAD[0], 8'haa);
            reg_agent.write_byte(OFFSET_PAYLOAD[0] + 2, 8'hcc);
            write_reg(OFFSET_LENGTH, 3);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_STATUS, 4);
            `FAIL_IF(card_info_if.published);
            `FAIL_IF(card_info_if.provider_error);
            host_agent.read_reg(HOST_STATUS, host_status);
            `FAIL_UNLESS(host_status.rejected);
            `FAIL_IF(host_status.valid || host_status.busy || host_status.failed);
            reg_agent.write_byte(OFFSET_PAYLOAD[0] + 1, 8'hbb);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_STATUS, 1);
            check_reg(OFFSET_PAYLOAD[0], 32'h00ccbbaa);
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
            `FAIL_IF(card_info_if.published);
            `FAIL_IF(card_info_if.provider_error);
        `SVTEST_END

        `SVTEST(maximum_length_and_busy_write_protection)
            cardinfo_reg_pkg::reg_status_t host_status;
            for (int i = 0; i < 128; i++) write_reg(OFFSET_PAYLOAD[0] + i*4, {byte'(4*i+3), byte'(4*i+2), byte'(4*i+1), byte'(4*i)});
            write_reg(OFFSET_LENGTH, 511);
            write_reg(OFFSET_COMMAND, 1);
            `FAIL_UNLESS(DUT.busy);
            `FAIL_IF(card_info_if.published);
            `FAIL_UNLESS_EQUAL(card_info_if.snapshot_len, 0);
            host_agent.read_reg(HOST_STATUS, host_status);
            `FAIL_UNLESS(host_status.busy);
            `FAIL_IF(host_status.valid);
            write_reg(OFFSET_PAYLOAD[0], '1, 1);
            write_reg(OFFSET_LENGTH, 1, 1);
            write_reg(OFFSET_COMMAND, 2, 1);
            wait_complete();
            `FAIL_UNLESS(card_info_if.published);
            `FAIL_UNLESS_EQUAL(card_info_if.snapshot_len, 511);
            host_agent.read_reg(HOST_STATUS, host_status);
            `FAIL_UNLESS(host_status.valid);
            `FAIL_IF(host_status.busy);
            `FAIL_UNLESS_EQUAL(host_status.length, 511);
            for (int i = 0; i < 128; i++)
                check_reg(OFFSET_PAYLOAD[0] + i*4, {byte'(4*i+3), byte'(4*i+2), byte'(4*i+1), byte'(4*i)});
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
            `FAIL_UNLESS(card_info_if.published);
            `FAIL_IF(card_info_if.provider_error);
            check_reg(OFFSET_LENGTH, 4);
            check_reg(OFFSET_PAYLOAD[0], 32'h12345678);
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
            `FAIL_IF(card_info_if.provider_error);
            write_reg(OFFSET_COMMAND, 1);
            @(negedge clk);
            aresetn = 0;
            repeat (8) @(negedge clk);
            `FAIL_UNLESS(DUT.busy);
            aresetn = 1;
            wait_complete();
            check_reg(OFFSET_STATUS, 1);
            check_reg(OFFSET_PAYLOAD[0] + 508, 32'h12345678);
        `SVTEST_END

        `SVTEST(initialization_reset_clears_publication_and_coverage)
            write_reg(OFFSET_PAYLOAD[0], '1);
            write_reg(OFFSET_LENGTH, 4);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            `FAIL_UNLESS(card_info_if.published);
            @(negedge clk);
            srst = 1;
            repeat (4) @(negedge clk);
            srst = 0;
            `FAIL_IF(card_info_if.published);
            `FAIL_UNLESS_EQUAL(card_info_if.snapshot_len, 0);
            check_reg(OFFSET_PAYLOAD[0], 0);
            reg_agent.write_byte(OFFSET_PAYLOAD[0], 8'haa);
            write_reg(OFFSET_LENGTH, 4);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_STATUS, 4);
            write_reg(OFFSET_PAYLOAD[0], 32'h12345678);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_reg(OFFSET_PAYLOAD[0], 32'h12345678);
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
            `FAIL_IF(card_info_if.published);
            `FAIL_IF(card_info_if.rsp_valid || card_info_if.data_valid);
        `SVTEST_END

        `SVTEST(host_lookup_diagnostic_and_clear)
            cardinfo_reg_pkg::reg_status_t host_status;
            // The firmware can publish these two written bytes. Field lookup
            // fails because the value length extends beyond the snapshot.
            write_reg(OFFSET_PAYLOAD[0], 32'h00000821);
            write_reg(OFFSET_LENGTH, 2);
            write_reg(OFFSET_COMMAND, 1);
            wait_complete();
            check_field(FIELD_CARD_SN, "", FIELD_ERROR);
            host_agent.read_reg(HOST_STATUS, host_status);
            `FAIL_UNLESS(host_status.valid && host_status.lookup_error);
            `FAIL_UNLESS_EQUAL(host_status.length, 2);
            `FAIL_IF(host_status.failed || host_status.rejected);

            @(negedge host_clk);
            host_aresetn = 0;
            repeat (16) @(negedge host_clk);
            host_aresetn = 1;
            host_agent.read_reg(HOST_STATUS, host_status);
            `FAIL_UNLESS(host_status.lookup_error);

            host_agent.write_reg(HOST_COMMAND, 0);
            host_agent.read_reg(HOST_STATUS, host_status);
            `FAIL_UNLESS(host_status.lookup_error);
            host_agent.write_reg(HOST_COMMAND, 1);
            host_agent.read_reg(HOST_STATUS, host_status);
            `FAIL_UNLESS(host_status.valid);
            `FAIL_IF(host_status.lookup_error);

            check_field(FIELD_CARD_SN, "", FIELD_ERROR);
            host_agent.write_byte(HOST_COMMAND + 1, 8'hff);
            host_agent.read_reg(HOST_STATUS, host_status);
            `FAIL_UNLESS(host_status.valid && host_status.lookup_error);
            check_reg(OFFSET_STATUS, 1);
            check_reg(OFFSET_PAYLOAD[0], 32'h00000821);
            write_reg(OFFSET_LENGTH, 3, 1);
        `SVTEST_END

        `SVTEST(terminal_failure_and_provider_reset)
            cardinfo_reg_pkg::reg_status_t host_status;
            write_reg(OFFSET_COMMAND, 2);
            check_reg(OFFSET_STATUS, 8);
            `FAIL_UNLESS(card_info_if.provider_error);
            host_agent.read_reg(HOST_STATUS, host_status);
            `FAIL_UNLESS(host_status.failed);
            `FAIL_IF(host_status.valid || host_status.lookup_error);
            write_reg(OFFSET_PAYLOAD[0], 0, 1);
            write_reg(OFFSET_LENGTH, 4, 1);
            write_reg(OFFSET_COMMAND, 1, 1);
            @(negedge clk);
            srst = 1;
            repeat (4) @(negedge clk);
            srst = 0;
            check_reg(OFFSET_STATUS, 0);
            `FAIL_IF(card_info_if.provider_error);
            `FAIL_IF(card_info_if.published);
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
