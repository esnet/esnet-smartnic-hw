`include "svunit_defines.svh"
`undef SVUNIT_TIMEOUT
`define SVUNIT_TIMEOUT 10us

module xilinx_dcmac_core_reset_unit_test;
    timeunit 1ns;
    timeprecision 1ps;
    import svunit_pkg::svunit_testcase;
    string name = "xilinx_dcmac_core_reset_ut";
    svunit_testcase svunit_ut;

    logic init_clk_free;
    logic core_clk_free;
    logic init_enable = 1'b1;
    logic core_enable = 1'b1;
    wire init_clk = init_clk_free && init_enable;
    wire core_clk = core_clk_free && core_enable;
    logic [1:0] gt_rx_reset_done = '0;
    logic [1:0] gt_tx_reset_done = '0;
    logic rx_core_reset;
    logic tx_core_reset;
    `SVUNIT_CLK_GEN(init_clk_free, 5ns);
    `SVUNIT_CLK_GEN(core_clk_free, 640ps);

    xilinx_dcmac_core_reset DUT (.*);

    // Check real elapsed pulse width and destination-clock cycles on release.
    bit check_pulses = 0;
    realtime rx_asserted_at;
    realtime tx_asserted_at;
    int rx_edges = 0;
    int tx_edges = 0;
    always @(posedge rx_core_reset) begin
        rx_asserted_at = $realtime;
        rx_edges = 0;
    end
    always @(posedge tx_core_reset) begin
        tx_asserted_at = $realtime;
        tx_edges = 0;
    end
    always @(posedge core_clk) begin
        if (rx_core_reset) rx_edges++;
        if (tx_core_reset) tx_edges++;
    end
    always @(negedge rx_core_reset) begin
        if (check_pulses) begin
            `FAIL_UNLESS($realtime - rx_asserted_at >= 24.0);
            `FAIL_UNLESS(rx_edges >= 19);
        end
    end
    always @(negedge tx_core_reset) begin
        if (check_pulses) begin
            `FAIL_UNLESS($realtime - tx_asserted_at >= 24.0);
            `FAIL_UNLESS(tx_edges >= 19);
        end
    end

    function void build();
        svunit_ut = new(name);
    endfunction

    // Vendor master-reset done outputs update in the init_clk domain.
    task automatic drive_done(input logic [1:0] rx, input logic [1:0] tx);
        @(posedge init_clk);
        gt_rx_reset_done <= rx;
        gt_tx_reset_done <= tx;
        @(negedge init_clk);
    endtask

    task setup();
        svunit_ut.setup();
        @(negedge init_clk_free);
        init_enable = 1'b1;
        @(negedge core_clk_free);
        core_enable = 1'b1;
        drive_done('0, '0);
        #1ps;
        `FAIL_UNLESS_EQUAL(rx_core_reset, 1'b1);
        `FAIL_UNLESS_EQUAL(tx_core_reset, 1'b1);
        check_pulses = 1;
    endtask

    task teardown();
        svunit_ut.teardown();
    endtask

    task automatic wait_released(input bit rx = 1, input bit tx = 1);
        for (int i = 0; i < 200; i++) begin
            @(posedge core_clk);
            #1ps;
            if ((!rx || rx_core_reset === 1'b0) &&
                (!tx || tx_core_reset === 1'b0)) return;
        end
        `FAIL_IF(1);
    endtask

    `SVUNIT_TESTS_BEGIN

        `SVTEST(startup_not_ready)
            #100ns;
            `FAIL_UNLESS_EQUAL(rx_core_reset, 1'b1);
            `FAIL_UNLESS_EQUAL(tx_core_reset, 1'b1);
        `SVTEST_END

        `SVTEST(both_quads_and_independent_directions)
            drive_done(2'b10, 2'b01);
            #100ns;
            `FAIL_UNLESS_EQUAL(rx_core_reset, 1'b1);
            `FAIL_UNLESS_EQUAL(tx_core_reset, 1'b1);
            drive_done(2'b10, 2'b11);
            wait_released(0, 1);
            `FAIL_UNLESS_EQUAL(rx_core_reset, 1'b1);
            drive_done(2'b11, 2'b11);
            wait_released();
        `SVTEST_END

        `SVTEST(release_waits_for_source_clock)
            @(posedge init_clk);
            gt_rx_reset_done <= '1;
            gt_tx_reset_done <= '1;
            @(negedge init_clk_free);
            init_enable = 1'b0;
            #100ns;
            `FAIL_UNLESS_EQUAL(rx_core_reset, 1'b1);
            `FAIL_UNLESS_EQUAL(tx_core_reset, 1'b1);
            @(negedge init_clk_free);
            init_enable = 1'b1;
            wait_released();
        `SVTEST_END

        `SVTEST(release_waits_for_core_clock)
            @(negedge core_clk_free);
            core_enable = 1'b0;
            drive_done('1, '1);
            #100ns;
            `FAIL_UNLESS_EQUAL(rx_core_reset, 1'b1);
            `FAIL_UNLESS_EQUAL(tx_core_reset, 1'b1);
            @(negedge core_clk_free);
            core_enable = 1'b1;
            wait_released();
        `SVTEST_END

        `SVTEST(assertion_with_both_clocks_stopped)
            drive_done('1, '1);
            wait_released();
            @(negedge init_clk_free);
            init_enable = 1'b0;
            @(negedge core_clk_free);
            core_enable = 1'b0;
            #1ns;
            gt_tx_reset_done[1] = 1'b0;
            #1ps;
            `FAIL_UNLESS_EQUAL(tx_core_reset, 1'b1);
            `FAIL_UNLESS_EQUAL(rx_core_reset, 1'b0);
            #1ns;
            gt_rx_reset_done[0] = 1'b0;
            #1ps;
            `FAIL_UNLESS_EQUAL(rx_core_reset, 1'b1);
            @(negedge init_clk_free);
            init_enable = 1'b1;
            @(negedge core_clk_free);
            core_enable = 1'b1;
            drive_done('1, '1);
            wait_released();
        `SVTEST_END

        `SVTEST(short_requests_from_each_quad)
            drive_done('1, '1);
            wait_released();
            for (int quad = 0; quad < 2; quad++) begin
                @(negedge init_clk);
                #4ns;
                gt_tx_reset_done[quad] = 1'b0;
                #1ps;
                `FAIL_UNLESS_EQUAL(tx_core_reset, 1'b1);
                `FAIL_UNLESS_EQUAL(rx_core_reset, 1'b0);
                @(posedge init_clk);
                gt_tx_reset_done <= '1;
                wait_released();
                @(negedge init_clk);
                #4ns;
                gt_rx_reset_done[quad] = 1'b0;
                #1ps;
                `FAIL_UNLESS_EQUAL(rx_core_reset, 1'b1);
                `FAIL_UNLESS_EQUAL(tx_core_reset, 1'b0);
                @(posedge init_clk);
                gt_rx_reset_done <= '1;
                wait_released();
            end
        `SVTEST_END

        `SVTEST(reassertion_during_hold)
            realtime last_release;
            drive_done('1, '1);
            wait_released();
            drive_done('1, 2'b10);
            drive_done('1, '1);
            #10ns;
            `FAIL_UNLESS_EQUAL(tx_core_reset, 1'b1);
            drive_done('1, 2'b01);
            @(posedge init_clk);
            gt_tx_reset_done <= '1;
            last_release = $realtime;
            wait_released();
            `FAIL_UNLESS($realtime - last_release >= 24.0);
        `SVTEST_END

    `SVUNIT_TESTS_END
endmodule : xilinx_dcmac_core_reset_unit_test
