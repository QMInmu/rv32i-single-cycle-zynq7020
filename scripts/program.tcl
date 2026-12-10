set root [file normalize [file join [file dirname [info script]] ..]]
set image [file join $root build navigator.bit]
if {![file isfile $image]} { error "Build navigator.bit first" }
open_hw_manager
connect_hw_server -url localhost:3121
set targets [get_hw_targets -quiet]
if {[llength $targets] != 1} { error "Expected one connected JTAG target, found [llength $targets]" }
open_hw_target [lindex $targets 0]
set devices [get_hw_devices -quiet -filter {PART == xc7z020}]
if {[llength $devices] != 1} { error "Expected one xc7z020 in the JTAG chain" }
set dev [lindex $devices 0]
current_hw_device $dev
set_property PROGRAM.FILE $image $dev
program_hw_devices $dev
refresh_hw_device $dev
puts "NAVIGATOR_JTAG_PROGRAM_PASS [get_property PART $dev]"
close_hw_target
disconnect_hw_server
close_hw_manager
