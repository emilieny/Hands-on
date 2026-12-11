# ============================================================
# Script de sintese inicial do MiniSoC AES
# ============================================================

# ------------------------------------------------------------
# Carregar configuracao
# ------------------------------------------------------------

set script_dir [file dirname [file normalize [info script]]]
set repo_root [file normalize [file join $script_dir ..]]
set report_dir [file join $script_dir reports]
set work_dir [file join $script_dir work]
file mkdir $report_dir $work_dir

if {[info exists ::env(MINISOC_TARGET_LIBRARY)]} {
    set target_library_path [file normalize $::env(MINISOC_TARGET_LIBRARY)]
} else {
    set target_library_path [file join $repo_root libs saed32rvt_tt1p05v25c.db]
}

if {![file isfile $target_library_path]} {
    error "Biblioteca alvo nao encontrada: $target_library_path"
}

set library_dir [file dirname $target_library_path]
set target_library [file tail $target_library_path]
set synthetic_library dw_foundation.sldb
set default_search_path [get_app_var search_path]
set search_path [concat \
    [list $repo_root [file join $repo_root libs] $library_dir] \
    $default_search_path]
set_app_var search_path $search_path
set_app_var target_library $target_library
set_app_var synthetic_library $synthetic_library
set_app_var link_library [list * $target_library $synthetic_library]
set_app_var hdlin_check_no_latch true

define_design_lib WORK -path $work_dir

# ------------------------------------------------------------
# Ler RTL
# ------------------------------------------------------------

set rtl_dir [file join $repo_root rtl]
set pll_stub_file [file join $script_dir minisoc_pll_mock_blackbox.sv]
set rtl_files [list \
    [file join $rtl_dir minisoc_aes minisoc_aes_sbox.sv] \
    [file join $rtl_dir minisoc_aes minisoc_aes_sub_bytes.sv] \
    [file join $rtl_dir minisoc_aes minisoc_aes_shift_rows.sv] \
    [file join $rtl_dir minisoc_aes minisoc_aes_mix_columns.sv] \
    [file join $rtl_dir minisoc_aes minisoc_aes_add_round_key.sv] \
    [file join $rtl_dir minisoc_aes minisoc_aes_inv_sbox.sv] \
    [file join $rtl_dir minisoc_aes minisoc_aes_inv_sub_bytes.sv] \
    [file join $rtl_dir minisoc_aes minisoc_aes_inv_shift_rows.sv] \
    [file join $rtl_dir minisoc_aes minisoc_aes_inv_mix_columns.sv] \
    [file join $rtl_dir minisoc_aes minisoc_aes_key_exp.sv] \
    [file join $rtl_dir minisoc_aes minisoc_aes_dp.sv] \
    [file join $rtl_dir minisoc_aes minisoc_aes_top.sv] \
    [file join $rtl_dir minisoc_spi minisoc_spi.sv] \
    $pll_stub_file \
    [file join $rtl_dir minisoc_mem minisoc_memory.sv] \
    [file join $rtl_dir minisoc_top.sv]]

analyze -format sverilog $rtl_files

# ------------------------------------------------------------
# Elaborar
# ------------------------------------------------------------

elaborate minisoc_top
current_design minisoc_top
link

# The PLL RTL is a simulation model, not a physical PLL implementation.
# Synthesis reads an empty black-box stub instead of the simulation model.
set pll_design [get_designs minisoc_pll_mock]
if {[sizeof_collection $pll_design] != 1} {
    error "Esperado exatamente um design minisoc_pll_mock apos elaboracao."
}
if {[catch {
    set_dont_touch $pll_design
} black_box_error]} {
    puts stderr "ERRO: nao foi possivel preservar o stub do PLL: $black_box_error"
    exit 1
}
set pll_instances [get_cells -hierarchical -filter "ref_name == minisoc_pll_mock"]
if {[sizeof_collection $pll_instances] != 1} {
    puts stderr "ERRO: nao foi encontrada exatamente uma instancia black box do PLL."
    exit 1
}
set_dont_touch $pll_instances
link

# ------------------------------------------------------------
# Constraints
# ------------------------------------------------------------

if {[catch {
    read_sdc [file join $script_dir minisoc_provisional.sdc]
} sdc_error]} {
    puts stderr "ERRO: falha ao ler o SDC: $sdc_error"
    exit 1
}

# ------------------------------------------------------------
# Verificacao do design
# ------------------------------------------------------------

puts "\n=================================================="
puts "CHECK DESIGN"
puts "=================================================="

redirect -file [file join $report_dir check_design.rpt] {
    check_design
}

# ------------------------------------------------------------
# Relatorios pre-sintese
# ------------------------------------------------------------

redirect -file [file join $report_dir area_pre.rpt] {
    report_area -hierarchy
}

redirect -file [file join $report_dir timing_pre.rpt] {
    report_timing -max_paths 10
}

# ------------------------------------------------------------
# Sintese
# ------------------------------------------------------------

puts "\n=================================================="
puts "INICIANDO SINTESE"
puts "=================================================="

if {[catch {
    set_svf [file join $report_dir default.svf]
} svf_error]} {
    puts stderr "ERRO: nao foi possivel configurar o arquivo SVF: $svf_error"
    exit 1
}

# No area target was provided; do not impose an arbitrary set_max_area value.
if {[catch {
    compile_ultra -no_autoungroup
} synthesis_error]} {
    puts stderr "ERRO: compile_ultra falhou: $synthesis_error"
    exit 1
}

# ------------------------------------------------------------
# Relatorios pos-sintese
# ------------------------------------------------------------

redirect -file [file join $report_dir area_pos.rpt] {
    report_area -hierarchy
}

redirect -file [file join $report_dir timing_relatorio.rpt] {
    report_timing -max_paths 10
}

redirect -file [file join $report_dir power.rpt] {
    report_power
}

redirect -file [file join $report_dir setup_violations.rpt] {
    report_constraint -all_violators
}

# ------------------------------------------------------------
# Exportar netlist e salvar sessao do DC
# ------------------------------------------------------------

write -format verilog -hierarchy \
    -output [file join $script_dir minisoc_top_netlist.v]
write -format verilog -hierarchy \
    -output [file join $script_dir minisoc_top_syn.v]
write -format ddc -hierarchy \
    -output [file join $script_dir minisoc_top_syn.ddc]
write_file -format ddc -hierarchy \
    -output [file join $script_dir minisoc_top.ddc]

puts "\n=================================================="
puts "SINTESE CONCLUIDA"
puts "=================================================="
puts "Relatorios: $report_dir"
puts "Netlist: [file join $script_dir minisoc_top_netlist.v]"
puts "PLL usa stub black box de sintese; memoria sintetizada do RTL."
puts "Power usa estimativa vectorless; constraints sao provisionais."
puts "=================================================="
