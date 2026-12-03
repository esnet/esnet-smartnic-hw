// DCMAC core resets for two GT quads in master-reset mode.
module xilinx_dcmac_core_reset (
    input  logic       init_clk,
    input  logic       core_clk,
    input  logic [1:0] gt_rx_reset_done,
    input  logic [1:0] gt_tx_reset_done,
    output logic       rx_core_reset,
    output logic       tx_core_reset
);
    // At least 24 ns and eight core-clock cycles at 781.25 MHz.
    localparam int CORE_RESET_HOLD_CYCLES = 19;
    logic rx_core_reset_sync;
    logic tx_core_reset_sync;

    // GT master-reset done outputs are synchronous to init_clk. Register the
    // combined condition there before transferring it to the core-clock domain.
    sync_reset #(
        .INPUT_ACTIVE_HIGH ( 0 ),
        .OUTPUT_ACTIVE_LOW ( 0 )
    ) sync_rx_core_reset (
        .clk_in  ( init_clk ),
        .rst_in  ( &gt_rx_reset_done ),
        .clk_out ( core_clk ),
        .rst_out ( rx_core_reset_sync )
    );

    sync_reset #(
        .INPUT_ACTIVE_HIGH ( 0 ),
        .OUTPUT_ACTIVE_LOW ( 0 )
    ) sync_tx_core_reset (
        .clk_in  ( init_clk ),
        .rst_in  ( &gt_tx_reset_done ),
        .clk_out ( core_clk ),
        .rst_out ( tx_core_reset_sync )
    );

    util_reset_stretch #(
        .HOLD_CYCLES ( CORE_RESET_HOLD_CYCLES )
    ) i_util_reset_stretch__rx_core (
        .clk     ( core_clk ),
        .rst_in  ( rx_core_reset_sync ),
        .rst_out ( rx_core_reset )
    );

    util_reset_stretch #(
        .HOLD_CYCLES ( CORE_RESET_HOLD_CYCLES )
    ) i_util_reset_stretch__tx_core (
        .clk     ( core_clk ),
        .rst_in  ( tx_core_reset_sync ),
        .rst_out ( tx_core_reset )
    );
endmodule : xilinx_dcmac_core_reset
