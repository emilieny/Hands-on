`timescale 1ns/1ps

module minisoc_memory (
    input  logic        mem_clk,
    input  logic [9:0]  mem_i_addr,
    input  logic [31:0] mem_i_data,
    input  logic        mem_i_wr_en,
    output logic [31:0] mem_o_data,
    input  logic        mem_sel_aes,
    input  logic        aes_mem_clk,
    input  logic [9:0]  aes_mem_i_addr,
    input  logic [31:0] aes_mem_i_data,
    input  logic        aes_mem_i_wr_en,
    output logic [31:0] aes_mem_o_data
);

    logic [31:0] memory [0:1023];
    logic [9:0] selected_addr;
    logic [31:0] selected_data;
    logic selected_wr_en;
    logic selected_clk;
    logic [31:0] read_data;

    // The owner selects the only active address, data, write enable, and clock.
    always_comb begin
        if (mem_sel_aes) begin
            selected_addr = aes_mem_i_addr;
            selected_data = aes_mem_i_data;
            selected_wr_en = aes_mem_i_wr_en;
            selected_clk = aes_mem_clk;
        end else begin
            selected_addr = mem_i_addr;
            selected_data = mem_i_data;
            selected_wr_en = mem_i_wr_en;
            selected_clk = mem_clk;
        end
    end

    // Synchronous single-port memory. Contents intentionally have no reset.
    always_ff @(posedge selected_clk) begin
        if (selected_wr_en)
            memory[selected_addr] <= selected_data;
        else
            read_data <= memory[selected_addr];
    end

    assign mem_o_data = read_data;
    assign aes_mem_o_data = read_data;

endmodule
