set_param general.maxThreads 4
set checkpoint [lindex $argv 0]
open_checkpoint $checkpoint
report_cdc -details -all_checks_per_endpoint -file [file join [file dirname $checkpoint] card_info_vpd_cdc.rpt]
set unsafe [get_cdc_violations -quiet -filter {CHECK == CDC-10 || CHECK == CDC-11}]
if {[llength $unsafe]} {error "Unexpected combinational or duplicated reset crossing: $unsafe"}
if {![llength [get_cells -hier -filter {NAME =~ i_cache/*}]]} {
    error "Card-info cache was optimized away"
}
puts "PASS: Published card info reaches VPD without CDC-10 or CDC-11"
set critical [get_cdc_violations -quiet -filter {SEVERITY == Critical}]
if {[llength $critical]} {error "Unexpected critical CDC findings: $critical"}
close_design
exit
