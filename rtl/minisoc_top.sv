`timescale 1ns/1ps

module minisoc_top (
    input  logic        clk,
    input  logic        rst_n,
    input  logic        spi_sclk,
    input  logic        spi_cs_n,
    input  logic        spi_mosi,
    output logic        spi_miso,
    input  logic        mem_clk,
    input  logic [31:0] mem_i_data,
    input  logic        mem_i_wr_en,
    input  logic [9:0]  mem_i_addr,
    output logic [31:0] mem_o_data
);

    logic sys_clk;
    logic pll_locked;
    logic sys_reset_n;
    logic [1:0] sys_reset_release;

    logic [127:0] cfg_key_clk;
    logic [127:0] cfg_iv_clk;
    logic [63:0] cfg_counter_clk;
    logic [31:0] cfg_num_blocks_clk;
    logic aes_start_clk;
    logic aes_decrypt_clk;
    logic [2:0] aes_mode_clk;
    logic mem_sel_aes;
    logic pll_enable;
    logic [1:0] pll_div_sel;

    logic [127:0] command_key_clk;
    logic [127:0] command_iv_clk;
    logic [63:0] command_counter_clk;
    logic [31:0] command_num_blocks_clk;
    logic command_decrypt_clk;
    logic [2:0] command_mode_clk;
    logic command_toggle_clk;
    logic command_ack_sys;
    logic command_ack_sync_1;
    logic command_ack_sync_2;
    logic command_toggle_sync_1;
    logic command_toggle_sync_2;
    logic command_toggle_seen_sys;

    logic [127:0] command_key_sys;
    logic [127:0] command_iv_sys;
    logic [63:0] command_counter_sys;
    logic [31:0] command_num_blocks_sys;
    logic command_decrypt_sys;
    logic [2:0] command_mode_sys;
    logic aes_start_sys;

    logic aes_busy_sys;
    logic aes_done_sys;
    logic aes_error_sys;
    logic [8:0] aes_blocks_done_sys;
    logic aes_busy_sync_1;
    logic aes_busy_sync_2;
    logic aes_done_sync_1;
    logic aes_done_sync_2;
    logic aes_error_sync_1;
    logic aes_error_sync_2;
    logic [8:0] aes_blocks_done_gray_sys;
    logic [8:0] aes_blocks_done_gray_sync_1;
    logic [8:0] aes_blocks_done_gray_sync_2;
    logic [8:0] aes_blocks_done_clk;

    logic [9:0] aes_mem_addr;
    logic [31:0] aes_mem_i_data;
    logic aes_mem_i_wr_en;
    logic [31:0] aes_mem_o_data;

    function automatic logic [8:0] binary_to_gray(input logic [8:0] value);
        binary_to_gray = (value >> 1) ^ value;
    endfunction

    function automatic logic [8:0] gray_to_binary(input logic [8:0] value);
        logic [8:0] result;
        begin
            result[8] = value[8];
            for (int bit_index = 7; bit_index >= 0; bit_index--)
                result[bit_index] = result[bit_index + 1] ^ value[bit_index];
            gray_to_binary = result;
        end
    endfunction

    assign sys_reset_n = sys_reset_release[1];
    assign aes_blocks_done_gray_sys = binary_to_gray(aes_blocks_done_sys);
    assign aes_blocks_done_clk = gray_to_binary(aes_blocks_done_gray_sync_2);

    minisoc_pll_mock pll (
        .clk_ref(clk),
        .rst_n(rst_n),
        .enable(pll_enable),
        .div_sel(pll_div_sel),
        .sys_clk(sys_clk),
        .locked(pll_locked)
    );

    minisoc_spi spi_frontend (
        .clk(clk),
        .rst_n(rst_n),
        .spi_sclk(spi_sclk),
        .spi_cs_n(spi_cs_n),
        .spi_mosi(spi_mosi),
        .spi_miso(spi_miso),
        .cfg_key(cfg_key_clk),
        .cfg_iv(cfg_iv_clk),
        .cfg_counter(cfg_counter_clk),
        .cfg_num_blocks(cfg_num_blocks_clk),
        .aes_start(aes_start_clk),
        .aes_decrypt(aes_decrypt_clk),
        .aes_mode(aes_mode_clk),
        .aes_busy(aes_busy_sync_2),
        .aes_done(aes_done_sync_2),
        .aes_error(aes_error_sync_2),
        .aes_blocks_done(aes_blocks_done_clk),
        .mem_sel_aes(mem_sel_aes),
        .pll_enable(pll_enable),
        .pll_div_sel(pll_div_sel),
        .pll_locked(pll_locked)
    );

    minisoc_memory shared_memory (
        .control_rst_n(rst_n),
        .mem_clk(mem_clk),
        .mem_i_addr(mem_i_addr),
        .mem_i_data(mem_i_data),
        .mem_i_wr_en(mem_i_wr_en),
        .mem_o_data(mem_o_data),
        .mem_sel_aes(mem_sel_aes),
        .aes_mem_clk(sys_clk),
        .aes_clk_valid(pll_locked),
        .aes_mem_i_addr(aes_mem_addr),
        .aes_mem_i_data(aes_mem_i_data),
        .aes_mem_i_wr_en(aes_mem_i_wr_en),
        .aes_mem_o_data(aes_mem_o_data)
    );

    minisoc_aes_top aes_engine (
        .sys_clk(sys_clk),
        .rst_n(sys_reset_n),
        .start(aes_start_sys),
        .cfg_key(command_key_sys),
        .cfg_iv(command_iv_sys),
        .cfg_counter(command_counter_sys),
        .cfg_num_blocks(command_num_blocks_sys),
        .cfg_mode(command_mode_sys),
        .cfg_decrypt(command_decrypt_sys),
        .busy(aes_busy_sys),
        .done(aes_done_sys),
        .error(aes_error_sys),
        .blocks_done(aes_blocks_done_sys),
        .mem_addr(aes_mem_addr),
        .mem_i_data(aes_mem_i_data),
        .mem_wr_en(aes_mem_i_wr_en),
        .mem_o_data(aes_mem_o_data)
    );

    // Assert reset immediately on global reset or PLL unlock; release it after
    // two active system-clock edges for deterministic initialization.
    always_ff @(posedge sys_clk or negedge rst_n or negedge pll_locked) begin
        if (rst_n == 1'b0)
            sys_reset_release <= 2'b00;
        else if (pll_locked == 1'b0)
            sys_reset_release <= 2'b00;
        else
            sys_reset_release <= {sys_reset_release[0], 1'b1};
    end

    // The configuration bundle remains stable until its request is acknowledged.
    always_ff @(posedge clk or negedge rst_n or negedge pll_locked) begin
        if (rst_n == 1'b0) begin
            command_key_clk <= 128'b0;
            command_iv_clk <= 128'b0;
            command_counter_clk <= 64'b0;
            command_num_blocks_clk <= 32'b0;
            command_decrypt_clk <= 1'b0;
            command_mode_clk <= 3'b0;
            command_toggle_clk <= 1'b0;
            command_ack_sync_1 <= 1'b0;
            command_ack_sync_2 <= 1'b0;
            aes_busy_sync_1 <= 1'b0;
            aes_busy_sync_2 <= 1'b0;
            aes_done_sync_1 <= 1'b0;
            aes_done_sync_2 <= 1'b0;
            aes_error_sync_1 <= 1'b0;
            aes_error_sync_2 <= 1'b0;
            aes_blocks_done_gray_sync_1 <= 9'b0;
            aes_blocks_done_gray_sync_2 <= 9'b0;
        end else if (pll_locked == 1'b0) begin
            command_key_clk <= 128'b0;
            command_iv_clk <= 128'b0;
            command_counter_clk <= 64'b0;
            command_num_blocks_clk <= 32'b0;
            command_decrypt_clk <= 1'b0;
            command_mode_clk <= 3'b0;
            command_toggle_clk <= 1'b0;
            command_ack_sync_1 <= 1'b0;
            command_ack_sync_2 <= 1'b0;
            aes_busy_sync_1 <= 1'b0;
            aes_busy_sync_2 <= 1'b0;
            aes_done_sync_1 <= 1'b0;
            aes_done_sync_2 <= 1'b0;
            aes_error_sync_1 <= 1'b0;
            aes_error_sync_2 <= 1'b0;
            aes_blocks_done_gray_sync_1 <= 9'b0;
            aes_blocks_done_gray_sync_2 <= 9'b0;
        end else begin
            command_ack_sync_1 <= command_ack_sys;
            command_ack_sync_2 <= command_ack_sync_1;

            aes_busy_sync_1 <= aes_busy_sys;
            aes_busy_sync_2 <= aes_busy_sync_1;
            aes_done_sync_1 <= aes_done_sys;
            aes_done_sync_2 <= aes_done_sync_1;
            aes_error_sync_1 <= aes_error_sys;
            aes_error_sync_2 <= aes_error_sync_1;
            aes_blocks_done_gray_sync_1 <= aes_blocks_done_gray_sys;
            aes_blocks_done_gray_sync_2 <= aes_blocks_done_gray_sync_1;

            if (aes_start_clk && !aes_busy_sync_2 &&
                command_toggle_clk == command_ack_sync_2) begin
                command_key_clk <= cfg_key_clk;
                command_iv_clk <= cfg_iv_clk;
                command_counter_clk <= cfg_counter_clk;
                command_num_blocks_clk <= cfg_num_blocks_clk;
                command_decrypt_clk <= aes_decrypt_clk;
                command_mode_clk <= aes_mode_clk;
                command_toggle_clk <= ~command_toggle_clk;
            end
        end
    end

    // Transfer the bundled command and its toggle into the system-clock domain.
    always_ff @(posedge sys_clk or negedge sys_reset_n) begin
        if (!sys_reset_n) begin
            command_toggle_sync_1 <= 1'b0;
            command_toggle_sync_2 <= 1'b0;
            command_toggle_seen_sys <= 1'b0;
            command_ack_sys <= 1'b0;
            command_key_sys <= 128'b0;
            command_iv_sys <= 128'b0;
            command_counter_sys <= 64'b0;
            command_num_blocks_sys <= 32'b0;
            command_decrypt_sys <= 1'b0;
            command_mode_sys <= 3'b0;
            aes_start_sys <= 1'b0;
        end else begin
            command_toggle_sync_1 <= command_toggle_clk;
            command_toggle_sync_2 <= command_toggle_sync_1;
            aes_start_sys <= 1'b0;

            if (command_toggle_sync_2 != command_toggle_seen_sys &&
                !aes_busy_sys) begin
                command_toggle_seen_sys <= command_toggle_sync_2;
                command_key_sys <= command_key_clk;
                command_iv_sys <= command_iv_clk;
                command_counter_sys <= command_counter_clk;
                command_num_blocks_sys <= command_num_blocks_clk;
                command_decrypt_sys <= command_decrypt_clk;
                command_mode_sys <= command_mode_clk;
                command_ack_sys <= command_toggle_sync_2;
                aes_start_sys <= 1'b1;
            end
        end
    end

endmodule
