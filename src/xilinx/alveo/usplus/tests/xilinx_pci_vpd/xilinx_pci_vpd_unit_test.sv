`include "svunit_defines.svh"
//===================================
// (Failsafe) timeout
//===================================
`define SVUNIT_TIMEOUT 10ms

module xilinx_pci_vpd_unit_test;
    import svunit_pkg::svunit_testcase;
    import axi4l_verif_pkg::*;
    import pci_vpd_verif_pkg::*;

    string name = "xilinx_pci_vpd_ut";
    svunit_testcase svunit_ut;

    //===================================
    // Parameters
    //===================================
    localparam             PRODUCT_ID          = "ESnet SmartNIC";
    localparam             APPLICATION_ID      = "p4_only";
    localparam logic[31:0] BUILD_ID            = 92999;
    localparam             BUILD_GIT_REPO      = "esnet-smartnic-hw";
    localparam             BUILD_GIT_HASH      = "ab12cd34";
    localparam             BUILD_TIMESTAMP_STR = "1969-12-31T19:00:00Z";
    localparam logic[31:0] FLASH_REG_OFFSET    = 32'habcdef01;
    localparam logic[31:0] CMS_REG_OFFSET      = 32'h56782345;

    //===================================
    // DUT
    //===================================
    logic cms_clk;
    logic cms_srst;
    axi4l_intf axil_from_controller ();
    axi4l_intf axil_to_cms ();

    logic             init_done;
    logic             init_error;
    logic             init_early_read;
    logic [13:0]      init_time_ms;
    logic             init_done_mask;

`ifdef ONS_VPD
    logic             card_info_vld;
    logic [7:0]       card_info_len;
    logic             card_info_rd;
    logic [7:0]       card_info_rd_addr;
    logic [7:0]       card_info_rd_data;
    logic             card_info_rd_vld;
`else
    xilinx_alveo_cardinfo_intf card_info_if (.clk(cms_clk));
    xilinx_alveo_cardinfo_field_intf field_if (.clk(cms_clk));
    xilinx_alveo_cardinfo_lookup i_cardinfo_lookup (.cache_if(card_info_if), .field_if);
`endif

    logic             vpd_req;
    logic             vpd_wr_rd_n;
    logic [14:0]      vpd_addr;
    logic [7:0]       vpd_wr_data;
    logic [7:0]       vpd_rd_data;
    logic             vpd_rd_vld;

    logic             error_boot_timeout;
    logic             error_bad_axil_transaction;
    logic             error_card_info_length;
    logic             injected_card_info_error;

    pci_vpd_intf vpd_if (.clk(cms_clk));

`ifdef ONS_VPD
    xilinx_alveo_usplus_cms_cardinfo DUT0(.error_fetch_timeout(), .*);
`else
    assign card_info_if.srst = cms_srst;
    assign card_info_if.error = error_boot_timeout || error_bad_axil_transaction || error_card_info_length || injected_card_info_error;

    logic cms_card_info_vld;
    logic [7:0] cms_card_info_len;
    logic cms_card_info_rd;
    logic [7:0] cms_card_info_rd_addr;
    logic [7:0] cms_card_info_rd_data;
    logic cms_card_info_rd_vld;
    xilinx_alveo_usplus_cms_cardinfo DUT0 (
        .error_fetch_timeout(),
        .card_info_vld(cms_card_info_vld),
        .card_info_len(cms_card_info_len),
        .card_info_rd(cms_card_info_rd),
        .card_info_rd_addr(cms_card_info_rd_addr),
        .card_info_rd_data(cms_card_info_rd_data),
        .card_info_rd_vld(cms_card_info_rd_vld),
        .*
    );
    xilinx_alveo_usplus_vpd_cardinfo #(
        .FLASH_REG_OFFSET(FLASH_REG_OFFSET),
        .CMS_REG_OFFSET(CMS_REG_OFFSET)
    ) i_card_info (
        .clk(cms_clk),
        .srst(cms_srst),
        .source_vld(cms_card_info_vld),
        .source_len(cms_card_info_len),
        .source_rd(cms_card_info_rd),
        .source_rd_addr(cms_card_info_rd_addr),
        .source_rd_data(cms_card_info_rd_data),
        .source_rd_vld(cms_card_info_rd_vld),
        .card_info_vld(card_info_if.vld),
        .card_info_len(card_info_if.len),
        .card_info_rd(card_info_if.rd),
        .card_info_rd_addr(card_info_if.rd_addr),
        .card_info_rd_data(card_info_if.rd_data),
        .card_info_rd_vld(card_info_if.rd_vld),
        .*
    );
`endif
`ifdef ONS_VPD
    system_config_vpd
`else
    xilinx_alveo_vpd_image
`endif
    #(
`ifndef ONS_VPD
        .CLK_FREQ_HZ(50_000),
`endif
        .PRODUCT_ID          (PRODUCT_ID),
        .APPLICATION_ID      (APPLICATION_ID),
        .BUILD_ID            (BUILD_ID),
        .BUILD_GIT_REPO      (BUILD_GIT_REPO),
        .BUILD_GIT_HASH      (BUILD_GIT_HASH),
`ifdef ONS_VPD
        .FLASH_REG_OFFSET (FLASH_REG_OFFSET),
        .CMS_REG_OFFSET   (CMS_REG_OFFSET),
`endif
        .BUILD_TIMESTAMP_STR (BUILD_TIMESTAMP_STR)
    ) DUT1 (
`ifdef ONS_VPD
        .clk(cms_clk),
`else
        .vpd_if,
        .init_timeout(),
        .field_if,
`endif
        .srst(cms_srst),
        .*
    );

    //===================================
    // Testbench
    //===================================
    logic mb_timer_done;
    int mb_timer;

    xilinx_cms_model i_xilinx_cms_model (
        .cms_clk,
        .cms_srst,
        .axil_if ( axil_to_cms ),
        .*
    );

    std_reset_intf reset_if (.clk(cms_clk));

`ifdef ONS_VPD
    assign vpd_req = vpd_if.req;
    assign vpd_wr_rd_n = vpd_if.wr_rd_n;
    assign vpd_addr = vpd_if.addr;
    assign vpd_wr_data = vpd_if.wr_data;
    assign vpd_if.rd_vld = vpd_rd_vld;
    assign vpd_if.rd_data = vpd_rd_data;

`endif

    // Connect reset interface
    assign axil_from_controller.aclk = cms_clk;
    assign axil_from_controller.aresetn = !reset_if.reset;
    assign cms_srst = reset_if.reset;
    assign reset_if.ready = !reset_if.reset;

    // Agents
    axi4l_reg_agent #() axil_reg_agent;

    pci_vpd_intf_agent vpd_agent;

    // Assign AXI-L clock (50MHz)
    `SVUNIT_CLK_GEN(cms_clk, 10ns);

    // Reset
    task reset();
        reset_if.pulse(8);
    endtask

    //===================================
    // Build
    //===================================
    function void build();
        svunit_ut = new(name);

        // Build and connect reg agent
        axil_reg_agent = new();
        axil_reg_agent.axil_vif = axil_from_controller;
        axil_reg_agent.set_random_aw_w_alignment(1);

        // Build and connect VPD agent
        vpd_agent = new();
        vpd_agent.vpd_vif = vpd_if;
    endfunction


    //===================================
    // Setup for running the Unit Tests
    //===================================
    task setup();
        svunit_ut.setup();
        /* Place Setup Code Here */
        injected_card_info_error = 1'b0;
        init_done_mask = 1'b0;
        vpd_agent.idle();
        reset();
    endtask


    //===================================
    // Here we deconstruct anything we
    // need after running the Unit Tests
    //===================================
    task teardown();
        svunit_ut.teardown();
        /* Place Teardown Code Here */

    endtask


    //===================================
    // All tests are defined between the
    // SVUNIT_TESTS_BEGIN/END macros
    //
    // Each individual test must be
    // defined between `SVTEST(_NAME_)
    // `SVTEST_END
    //
    // i.e.
    //   `SVTEST(mytest)
    //     <test code>
    //   `SVTEST_END
    //===================================
    logic [31:0] rd_data;

    `SVUNIT_TESTS_BEGIN

        `SVTEST(hard_reset)
        `SVTEST_END

        `SVTEST(vpd_init)
            wait (init_done || init_error);
            `FAIL_UNLESS(init_done);
            `FAIL_IF(init_error);
            // Test write/read of regmap from controller
            axil_reg_agent.write_reg(cms_reg_pkg::OFFSET_MB_RESETN_REG, 32'h12345678);
            axil_reg_agent.read_reg(cms_reg_pkg::OFFSET_MB_RESETN_REG, rd_data);
            `FAIL_UNLESS_EQUAL(rd_data, 32'h12345678);
        `SVTEST_END

        `SVTEST(vpd_read_byte)
            byte rd_byte;
            wait (init_done || init_error);
            `FAIL_UNLESS(init_done);
            `FAIL_IF(init_error);
            vpd_agent.read_byte(0, rd_byte);
            `FAIL_UNLESS_EQUAL(rd_byte, pci_vpd_pkg::vpd_get_lrdt(pci_vpd_pkg::VPD_TAG_ID)); // First resource tag is ID
        `SVTEST_END

        `SVTEST(vpd_read)
            wait (init_done || init_error);
            `FAIL_UNLESS(init_done);
            `FAIL_IF(init_error);
            vpd_agent.read();
            `FAIL_UNLESS(vpd_agent.is_valid());
        `SVTEST_END

        `SVTEST(vpd_r_check)
            vpd_t vpd;
            vpd_r_t vpd_r;
            bit parse_error, checksum_error;
            wait (init_done || init_error);
            `FAIL_UNLESS(init_done);
            `FAIL_IF(init_error);
            vpd_agent.read();
            vpd = vpd_agent.get_vpd();
            `FAIL_UNLESS(vpd_agent.is_valid());
            vpd_r = vpd_parse_vpd_r(vpd);
            `FAIL_UNLESS(vpd_r.valid);
            `FAIL_UNLESS(vpd_r.checksum_ok);
        `SVTEST_END

        `SVTEST(all_text_fields_are_length_delimited)
            vpd_t image;
            vpd_r_t records;
            vpd_resource_t product;
            byte flash_offset[];
            byte cms_offset[];
            string expected_flash = "Flash offset  : 0xabcdef01";
            string expected_cms = "CMS offset    : 0x56782345";
            wait(init_done || init_error);
            `FAIL_UNLESS(init_done);
            `FAIL_IF(init_error);
            vpd_agent.read();
            `FAIL_UNLESS(vpd_agent.is_valid());
            image = vpd_agent.get_vpd();
            product = vpd_get_resource(image, pci_vpd_pkg::VPD_TAG_ID);
            `FAIL_UNLESS_EQUAL(product.value.size(), $bits(PRODUCT_ID)/8);
            foreach (product.value[i]) begin
                `FAIL_IF_EQUAL(product.value[i], 0);
            end
            records = vpd_parse_vpd_r(image);
            `FAIL_UNLESS(records.valid && records.checksum_ok);
            foreach (records.records[i]) begin
                if (records.records[i].name != "RV") begin
                    foreach (records.records[i].value[j]) begin
                        `FAIL_IF_EQUAL(records.records[i].value[j], 0);
                    end
                end
            end
            flash_offset = vpd_r_get_record_value(records, "VF");
            cms_offset = vpd_r_get_record_value(records, "VC");
            `FAIL_UNLESS_EQUAL(flash_offset.size(), expected_flash.len());
            `FAIL_UNLESS_EQUAL(cms_offset.size(), expected_cms.len());
            if (flash_offset.size() == expected_flash.len()) begin
                foreach (flash_offset[i]) begin
                    `FAIL_UNLESS_EQUAL(flash_offset[i], expected_flash.getc(i));
                end
            end
            if (cms_offset.size() == expected_cms.len()) begin
                foreach (cms_offset[i]) begin
                    `FAIL_UNLESS_EQUAL(cms_offset[i], expected_cms.getc(i));
                end
            end
        `SVTEST_END

        `SVTEST(vpd_r_default_check)
            vpd_t vpd;
            vpd_r_t vpd_r;
            bit parse_error, checksum_error;
            byte sn [];
            wait (init_done || init_error);
            `FAIL_UNLESS(init_done);
            `FAIL_IF(init_error);
            // Force static VPD data reporting only (no card info)
            init_done_mask = 1'b1;
            vpd_agent.read();
            vpd = vpd_agent.get_vpd();
            `FAIL_UNLESS(vpd_agent.is_valid());
            vpd_r = vpd_parse_vpd_r(vpd);
            `FAIL_UNLESS(vpd_r.valid);
            `FAIL_UNLESS(vpd_r.checksum_ok);
            sn = vpd_r_get_record_value(vpd_r, "SN");
            `FAIL_UNLESS_EQUAL(sn.size(), 0);
        `SVTEST_END

`ifndef ONS_VPD
        `SVTEST(completed_image_ignores_late_provider_error)
            wait(init_done || init_error);
            `FAIL_UNLESS(init_done);
            injected_card_info_error = 1;
            vpd_agent.read();
            `FAIL_UNLESS(vpd_agent.is_valid());
            `FAIL_UNLESS(init_done);
            `FAIL_IF(init_error);
        `SVTEST_END
`endif

        `SVTEST(sn_check)
            localparam byte EXP_SN [12] = "50121119CSPM";
            bit compare_ok;
            vpd_t vpd;
            vpd_r_t vpd_r;
            byte sn [];
            bit parse_error, checksum_error;
            wait (init_done || init_error);
            `FAIL_UNLESS(init_done);
            `FAIL_IF(init_error);
            vpd_agent.read();
            vpd = vpd_agent.get_vpd();
            `FAIL_UNLESS(vpd_agent.is_valid());
            vpd_r = vpd_parse_vpd_r(vpd);
            `FAIL_UNLESS(vpd_r.valid);
            `FAIL_UNLESS(vpd_r.checksum_ok);
            sn = vpd_r_get_record_value(vpd_r, "SN");
            `FAIL_UNLESS_EQUAL(sn.size(),$size(EXP_SN));
            compare_ok = 1'b1;
            foreach (sn[i]) if (sn[i] != EXP_SN[i]) compare_ok = 0;
            `FAIL_UNLESS(compare_ok);
        `SVTEST_END
    `SVUNIT_TESTS_END

endmodule


