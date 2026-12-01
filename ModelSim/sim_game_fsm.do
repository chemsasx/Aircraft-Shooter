# run in ModelSim:   cd to this ModelSim folder, then type   do sim_game_fsm.do
quit -sim
vlib work
vlog ../game_fsm.v tb_game_fsm.v
vsim work.tb_game_fsm

add wave -radix unsigned -label clk        /tb_game_fsm/clk
add wave -radix unsigned -label resetn     /tb_game_fsm/resetn
add wave -radix unsigned -label left_click /tb_game_fsm/left_click
add wave -radix unsigned -label p_dead     /tb_game_fsm/p_dead
add wave -radix unsigned -label b_dead     /tb_game_fsm/b_dead
add wave -radix unsigned -label state      /tb_game_fsm/state
add wave -radix unsigned -label playing    /tb_game_fsm/playing
add wave -radix unsigned -label player_won /tb_game_fsm/player_won

run -all
wave zoom full
