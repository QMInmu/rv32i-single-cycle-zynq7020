set root [file normalize [file join [file dirname [info script]] ..]]
set build [file join $root build]
set reports [file join $build reports]
file mkdir $reports
set_param general.maxThreads 8
create_project -force navigator [file join $build project] -part xc7z020clg400-2
add_files -norecurse [glob -directory [file join $root rtl] *.sv]
add_files -norecurse [file join $build firmware demo.mem]
add_files -fileset constrs_1 -norecurse [file join $root constraints navigator.xdc]
set_property top navigator_top [current_fileset]
add_files -fileset sim_1 -norecurse [file join $root tests board_tb.sv]
set_property top board_tb [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
update_compile_order -fileset sources_1
synth_design -top navigator_top -part xc7z020clg400-2
report_utilization -file [file join $reports utilization_synth.rpt]
opt_design
place_design
phys_opt_design
route_design
report_route_status -file [file join $reports route.rpt]
report_timing_summary -file [file join $reports timing.rpt]
report_utilization -file [file join $reports utilization.rpt]
report_drc -file [file join $reports drc.rpt]
write_checkpoint -force [file join $build navigator_routed.dcp]
set wns [get_property SLACK [get_timing_paths -max_paths 1]]
set whs [get_property SLACK [get_timing_paths -delay_type min -max_paths 1]]
puts "NAVIGATOR_50MHZ_SETUP_SLACK_NS=$wns"
puts "NAVIGATOR_50MHZ_HOLD_SLACK_NS=$whs"
if {$wns < 0 || $whs < 0} {
    error "50 MHz timing not met"
}
write_bitstream -force [file join $build navigator.bit]
puts "NAVIGATOR_BUILD_PASS"
