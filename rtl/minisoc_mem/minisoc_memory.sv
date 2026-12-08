`timescale 1ns/1ps

module minisoc_memory (
    input  logic        control_rst_n,
    input  logic        mem_clk,
    input  logic [9:0]  mem_i_addr,
    input  logic [31:0] mem_i_data,
    input  logic        mem_i_wr_en,
    output logic [31:0] mem_o_data,
    input  logic        mem_sel_aes,
    input  logic        aes_mem_clk,
    input  logic        aes_clk_valid,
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
    logic ext_clk_enable;
    logic aes_clk_enable;
    logic [31:0] read_data;

    // Break-before-make clock enables change only on their source clock's
    // falling edge, so ownership changes cannot create a truncated clock pulse.
    always_ff @(negedge mem_clk or negedge control_rst_n) begin
        if (!control_rst_n)
            ext_clk_enable <= 1'b0;
        else
            ext_clk_enable <= !mem_sel_aes && !aes_clk_enable;
    end

    always_ff @(negedge aes_mem_clk or negedge control_rst_n or
                negedge aes_clk_valid) begin
        if (control_rst_n == 1'b0)
            aes_clk_enable <= 1'b0;
        else if (aes_clk_valid == 1'b0)
            aes_clk_enable <= 1'b0;
        else
            aes_clk_enable <= mem_sel_aes && !ext_clk_enable;
    end

    // The active clock enable also selects the matching address/data bundle.
    always_comb begin
        if (aes_clk_enable) begin
            selected_addr = aes_mem_i_addr;
            selected_data = aes_mem_i_data;
            selected_wr_en = aes_mem_i_wr_en;
        end else begin
            selected_addr = mem_i_addr;
            selected_data = mem_i_data;
            selected_wr_en = mem_i_wr_en;
        end
    end

    assign selected_clk = (mem_clk & ext_clk_enable) |
                          (aes_mem_clk & aes_clk_enable);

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
