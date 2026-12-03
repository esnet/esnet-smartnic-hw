module xilinx_dcmac_core_reset_wrapper (
    input  logic       init_clk,
    input  logic       core_clk,
    input  logic [1:0] rx_done_in,
    input  logic [1:0] tx_done_in,
    output logic       rx_core_reset,
    output logic       tx_core_reset,
    output logic       negative_reset
);
    // Model the registered reset-done outputs of the GT master-reset logic.
    logic [1:0] gt_rx_reset_done = '0;
    logic [1:0] gt_tx_reset_done = '0;
    always_ff @(posedge init_clk) begin
        gt_rx_reset_done <= rx_done_in;
        gt_tx_reset_done <= tx_done_in;
    end

    xilinx_dcmac_core_reset DUT (.*);

    // The direct combinational crossing must remain visible to report_cdc.
    sync_areset negative_control (
        .rst_in  ( &gt_rx_reset_done ),
        .clk_out ( core_clk ),
        .rst_out ( negative_reset )
    );
endmodule : xilinx_dcmac_core_reset_wrapper
