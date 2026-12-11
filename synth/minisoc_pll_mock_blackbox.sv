(* blackbox *)
module minisoc_pll_mock (
    input  logic       clk_ref,
    input  logic       rst_n,
    input  logic       enable,
    input  logic [1:0] div_sel,
    output logic       sys_clk,
    output logic       locked
);
endmodule
