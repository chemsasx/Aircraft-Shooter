# run in ModelSim:   cd to this ModelSim folder, then type   do sim_laser.do
quit -sim
vlib work
vlog ../laser.v tb_laser.v
vsim work.tb_laser

add wave -radix unsigned -label clk            /tb_laser/clk
add wave -radix unsigned -label frame_tick     /tb_laser/frame_tick
add wave -radix unsigned -label aim_active     /tb_laser/aim_active
add wave -radix unsigned -label laser_fire     /tb_laser/laser_fire
add wave -radix unsigned -label p_x            /tb_laser/p_x
add wave -radix unsigned -label boss_in_front  /tb_laser/dut/boss_in_front
add wave -radix unsigned -label laser_hit      /tb_laser/laser_hit
add wave -radix unsigned -label laser_ready    /tb_laser/laser_ready
add wave -radix unsigned -label cooldown_count /tb_laser/dut/cooldown_count
add wave -radix unsigned -label show_count     /tb_laser/dut/show_count
add wave -radix unsigned -label beam_active    /tb_laser/beam_active
add wave -radix unsigned -label beam_is_laser  /tb_laser/beam_is_laser
add wave -radix unsigned -label beam_x         /tb_laser/beam_x
add wave -radix unsigned -label beam_y         /tb_laser/beam_y
add wave -radix unsigned -label beam_w         /tb_laser/beam_w
add wave -radix unsigned -label beam_h         /tb_laser/beam_h

run -all
wave zoom full
