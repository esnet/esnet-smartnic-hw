`include "svunit_defines.svh"
`define SVUNIT_TIMEOUT 5ms
module xilinx_alveo_versal_vpd_unit_test;
    import svunit_pkg::svunit_testcase;
    import pci_vpd_verif_pkg::*;
    import xilinx_pci_verif_pkg::*;
    import xilinx_alveo_versal_card_info_reg_pkg::*;

    string name = "xilinx_alveo_versal_vpd_ut";
    svunit_testcase svunit_ut;
    logic clk;
    logic cfg_clk;
    logic srst;
    logic bus_resetn;
    logic cfg_resetn;
    logic cfg_srst;
    logic ready;
    axi4l_intf firmware_if ();
    axi4l_intf host_if ();
    xilinx_alveo_cardinfo_intf provider_if (.clk(clk));
    xilinx_alveo_cardinfo_intf consumer_if (.clk(clk));
    xilinx_pci_cfg_ext_intf cfg_ext_if (.clk(cfg_clk));
    axi4l_verif_pkg::axi4l_reg_agent #() firmware;
    axi4l_verif_pkg::axi4l_reg_agent #() host;
    xilinx_pci_cfg_ext_intf_agent cfg_agent;
    xilinx_pci_cfg_ext_vpd_agent vpd_agents[2];

    `SVUNIT_CLK_GEN(clk, 5ns);
    `SVUNIT_CLK_GEN(cfg_clk, 2ns);
    assign firmware_if.aclk = clk;
    assign firmware_if.aresetn = bus_resetn;
    assign host_if.aclk = cfg_clk;
    assign host_if.aresetn = cfg_resetn;

    sync_areset i_sync_areset__cfg (
        .rst_in ( cfg_resetn ),
        .clk_out ( clk ),
        .rst_out ( cfg_srst )
    );

    axi4l_intf axil_cardinfo ();
    axi4l_intf_controller_term i_cardinfo_idle (.axi4l_if(axil_cardinfo));

    xilinx_alveo_versal_cardinfo cache (
        .srst,
        .axil_if ( firmware_if ),
        .axil_cardinfo,
        .card_info_if ( provider_if )
    );

    // Match the common shell's provider boundary, including coherent status.
    logic card_info_consumer_srst;
    xilinx_alveo_cardinfo_intf_cdc i_card_info_cdc (
        .consumer_srst ( card_info_consumer_srst ),
        .card_info_if_from_provider ( provider_if ),
        .card_info_if_to_consumer ( consumer_if )
    );

    xilinx_alveo_vpd #(
        .CLK_FREQ_HZ ( 4000 ), // Accelerate the watchdog for failure tests.
        .NUM_PHYS_FUNC ( 2 ),
        .CARD_INFO_EN ( 1 ),
        .APPLICATION_ID ( "card_info_test" )
    ) DUT (
        .clk,
        .srst,
        .cfg_srst,
        .ready,
        .cfg_ext_if,
        .axil_if ( host_if ),
        .card_info_consumer_srst,
        .card_info_if ( consumer_if )
    );

    function void build();
        svunit_ut = new(name);
        firmware = new("RPU", 1000, 1000);
        firmware.axil_vif = firmware_if;
        host = new("host", 1000, 1000);
        host.axil_vif = host_if;
        cfg_agent = new();
        cfg_agent.pci_cfg_ext_vif = cfg_ext_if;
        foreach (vpd_agents[i]) begin
            vpd_agents[i] = new($sformatf("pf%0d", i), i);
            vpd_agents[i].pci_cfg_ext_agent = cfg_agent;
        end
    endfunction

    task setup();
        svunit_ut.setup();
        srst = 1;
        bus_resetn = 0;
        cfg_resetn = 0;
        firmware.idle();
        host.idle();
        cfg_agent.idle();
        repeat (8) @(negedge clk);
        srst = 0;
        bus_resetn = 1;
        repeat (8) @(negedge clk);
    endtask

    task teardown();
        svunit_ut.teardown();
    endtask

    task append_record(input byte key, input string text, inout int addr);
        firmware.write_byte(OFFSET_PAYLOAD[0] + addr++, key);
        firmware.write_byte(OFFSET_PAYLOAD[0] + addr++, byte'(text.len() + 1));
        for (int i = 0; i < text.len(); i++)
            firmware.write_byte(OFFSET_PAYLOAD[0] + addr++, text.getc(i));
        firmware.write_byte(OFFSET_PAYLOAD[0] + addr++, 0);
    endtask

    task automatic publish();
        int addr = 0;
        append_record(8'h27, "V80 A1", addr);
        append_record(8'h21, "V80-0123456789", addr);
        firmware.write_reg(OFFSET_LENGTH, addr);
        firmware.write_reg(OFFSET_COMMAND, 1);
    endtask

    task release_host();
        cfg_resetn = 1;
        repeat (64) @(negedge clk);
    endtask

    task check_field(input vpd_r_t records, input string key, input string expected);
        byte value[];
        value = vpd_r_get_record_value(records, key);
        `FAIL_UNLESS_EQUAL(value.size(), expected.len());
        if (value.size() == expected.len()) begin
            for (int i = 0; i < expected.len(); i++) begin
                `FAIL_UNLESS_EQUAL(value[i], expected.getc(i));
            end
        end
    endtask

    task check_image(input bit dynamic);
        vpd_r_t records;
        byte value[];
        foreach (vpd_agents[i]) begin
            vpd_agents[i].read();
            `FAIL_UNLESS(vpd_agents[i].is_valid());
            records = vpd_parse_vpd_r(vpd_agents[i].get_vpd());
            `FAIL_UNLESS(records.valid && records.checksum_ok);
            check_field(records, "VA", "Application   : card_info_test");
            if (dynamic) begin
                check_field(records, "PN", "V80 A1");
                check_field(records, "SN", "V80-0123456789");
            end else begin
                value = vpd_r_get_record_value(records, "PN");
                `FAIL_UNLESS_EQUAL(value.size(), 0);
                value = vpd_r_get_record_value(records, "SN");
                `FAIL_UNLESS_EQUAL(value.size(), 0);
            end
            value = vpd_r_get_record_value(records, "VF");
            `FAIL_UNLESS_EQUAL(value.size(), 0);
            value = vpd_r_get_record_value(records, "VC");
            `FAIL_UNLESS_EQUAL(value.size(), 0);
        end
    endtask

    `SVUNIT_TESTS_BEGIN
        `SVTEST(identity_before_pcie_and_pcie_reset_retention)
            publish();
            wait(ready);
            `FAIL_UNLESS(DUT.init_done);
            `FAIL_IF(DUT.init_error);
            `FAIL_IF(cfg_resetn);
            release_host();
            check_image(1);
            cfg_resetn = 0;
            repeat (16) @(negedge clk);
            `FAIL_UNLESS(ready && provider_if.published);
            release_host();
            check_image(1);
        `SVTEST_END

        `SVTEST(rpu_bus_reset_retains_identity)
            publish();
            wait(ready);
            bus_resetn = 0;
            repeat (16) @(negedge clk);
            `FAIL_UNLESS(ready && provider_if.published);
            bus_resetn = 1;
            release_host();
            check_image(1);
        `SVTEST_END

        `SVTEST(acquisition_failure_uses_static_image)
            firmware.write_reg(OFFSET_COMMAND, 2);
            wait(ready);
            `FAIL_UNLESS(DUT.init_error);
            `FAIL_IF(DUT.init_timeout);
            release_host();
            check_image(0);
        `SVTEST_END

        `SVTEST(malformed_payload_uses_static_image)
            // A declared value extending past the committed buffer.
            firmware.write_reg(OFFSET_PAYLOAD[0], 32'h0000ff27);
            firmware.write_reg(OFFSET_LENGTH, 4);
            firmware.write_reg(OFFSET_COMMAND, 1);
            wait(ready);
            `FAIL_UNLESS(DUT.init_error);
            release_host();
            check_image(0);
        `SVTEST_END

        `SVTEST(missing_publication_times_out_and_late_commit_is_ignored)
            wait(ready);
            `FAIL_UNLESS(DUT.init_error && DUT.init_timeout);
            publish();
            wait(provider_if.published);
            repeat (100) @(negedge clk);
            `FAIL_UNLESS(DUT.init_error && DUT.init_timeout);
            release_host();
            check_image(0);
        `SVTEST_END
    `SVUNIT_TESTS_END
endmodule : xilinx_alveo_versal_vpd_unit_test
