set_param general.maxThreads 4
set checkpoint [lindex $argv 0]
open_checkpoint $checkpoint
set report_dir [file dirname $checkpoint]
report_cdc -details -all_checks_per_endpoint -file [file join $report_dir dcmac_core_reset_cdc.rpt]
set critical [get_cdc_violations -quiet -filter {SEVERITY == Critical}]
if {[llength $critical] != 1} {error "Expected only the negative-control critical crossing"}
foreach violation $critical {
    if {[get_property CHECK $violation] ne "CDC-10" ||
        ![string match {negative_control/*} [get_property ENDPOINT_PIN $violation]]} {
        error "Unexpected critical CDC finding: $violation"
    }
}
foreach direction {rx tx} {
    set source [get_cells -hierarchical -filter "NAME == DUT/sync_${direction}_core_reset/__sync_ff_rst_in_n_reg"]
    if {[llength $source] != 1} {error "Missing source-domain reset qualifier"}
    set clocks [get_clocks -of_objects [get_pins -of_objects $source -filter {REF_PIN_NAME == C}]]
    if {[get_property NAME $clocks] ne "init_clk"} {error "Reset qualifier is not clocked by init_clk"}
    set stages [get_cells -hierarchical -filter "NAME =~ DUT/sync_${direction}_core_reset/i_sync_areset/__sync_ff_reset_n_reg*"]
    if {[llength $stages] != 3} {error "Destination reset synchronizer was not retained"}
}
report_timing_summary -file [file join $report_dir dcmac_core_reset_timing.rpt]
puts "PASS: DCMAC reset transfers are source-qualified; no critical CDC in DUT; negative control reports CDC-10"
close_design
exit
