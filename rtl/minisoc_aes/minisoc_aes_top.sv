`timescale 1ns/1ps

module minisoc_aes_top (
    input  logic         sys_clk,
    input  logic         rst_n,
    input  logic         start,
    input  logic [127:0] cfg_key,
    input  logic [127:0] cfg_iv,
    input  logic [63:0]  cfg_counter,
    input  logic [31:0]  cfg_num_blocks,
    input  logic [2:0]   cfg_mode,
    input  logic         cfg_decrypt,
    output logic         busy,
    output logic         done,
    output logic         error,
    output logic [8:0]   blocks_done,
    output logic [9:0]   mem_addr,
    output logic [31:0]  mem_i_data,
    output logic         mem_wr_en,
    input  logic [31:0]  mem_o_data
);

    typedef enum logic [3:0] {
        ST_IDLE,
        ST_READ_WORD0,
        ST_READ_WORD1,
        ST_READ_WORD2,
        ST_READ_WORD3,
        ST_CAPTURE_WORD3,
        ST_START_AES,
        ST_WAIT_AES,
        ST_WRITE_WORD0,
        ST_WRITE_WORD1,
        ST_WRITE_WORD2,
        ST_WRITE_WORD3
    } state_t;

    state_t state;
    logic [127:0] key_reg;
    logic [127:0] iv_reg;
    logic [63:0] counter_reg;
    logic [8:0] num_blocks_reg;
    logic [2:0] mode_reg;
    logic decrypt_reg;
    logic [7:0] block_index;
    logic [127:0] block_input;
    logic [127:0] block_output;
    logic [127:0] chain_reg;
    logic [127:0] aes_data_in;
    logic [127:0] aes_data_out;
    logic aes_decrypt;
    logic aes_start;
    logic aes_busy;
    logic aes_done;
    logic reset;

    assign reset = !rst_n;
    assign aes_start = state == ST_START_AES;

    always_comb begin
        aes_decrypt = decrypt_reg;
        aes_data_in = block_input;
        case (mode_reg)
            3'b000: begin
                aes_data_in = block_input;
            end
            3'b001, 3'b010: begin
                if (!decrypt_reg)
                    aes_data_in = block_input ^ chain_reg;
            end
            3'b011, 3'b100: begin
                aes_decrypt = 1'b0;
                aes_data_in = chain_reg;
            end
            3'b101: begin
                aes_decrypt = 1'b0;
                aes_data_in = iv_reg ^ {64'b0, counter_reg};
            end
            default: begin
                aes_data_in = 128'b0;
            end
        endcase
    end

    always_comb begin
        mem_addr = {block_index, 2'b00};
        mem_i_data = 32'b0;
        mem_wr_en = 1'b0;
        case (state)
            ST_READ_WORD0: mem_addr = {block_index, 2'b00};
            ST_READ_WORD1: mem_addr = {block_index, 2'b00} + 10'd1;
            ST_READ_WORD2: mem_addr = {block_index, 2'b00} + 10'd2;
            ST_READ_WORD3: mem_addr = {block_index, 2'b00} + 10'd3;
            ST_WRITE_WORD0: begin
                mem_addr = {block_index, 2'b00};
                mem_i_data = block_output[127:96];
                mem_wr_en = 1'b1;
            end
            ST_WRITE_WORD1: begin
                mem_addr = {block_index, 2'b00} + 10'd1;
                mem_i_data = block_output[95:64];
                mem_wr_en = 1'b1;
            end
            ST_WRITE_WORD2: begin
                mem_addr = {block_index, 2'b00} + 10'd2;
                mem_i_data = block_output[63:32];
                mem_wr_en = 1'b1;
            end
            ST_WRITE_WORD3: begin
                mem_addr = {block_index, 2'b00} + 10'd3;
                mem_i_data = block_output[31:0];
                mem_wr_en = 1'b1;
            end
            default: begin
            end
        endcase
    end

    minisoc_aes_dp aes_dp (
        .clk(sys_clk),
        .reset(reset),
        .start(aes_start),
        .decrypt(aes_decrypt),
        .key(key_reg),
        .data_in(aes_data_in),
        .data_out(aes_data_out),
        .busy(aes_busy),
        .done(aes_done)
    );

    always_ff @(posedge sys_clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= ST_IDLE;
            key_reg <= 128'b0;
            iv_reg <= 128'b0;
            counter_reg <= 64'b0;
            num_blocks_reg <= 9'b0;
            mode_reg <= 3'b0;
            decrypt_reg <= 1'b0;
            block_index <= 8'b0;
            block_input <= 128'b0;
            block_output <= 128'b0;
            chain_reg <= 128'b0;
            busy <= 1'b0;
            done <= 1'b0;
            error <= 1'b0;
            blocks_done <= 9'b0;
        end else begin
            case (state)
                ST_IDLE: begin
                    if (start) begin
                        done <= 1'b0;
                        error <= 1'b0;
                        blocks_done <= 9'b0;
                        if (cfg_num_blocks == 0 || cfg_num_blocks > 256 ||
                            cfg_mode > 3'b101) begin
                            busy <= 1'b0;
                            done <= 1'b1;
                            error <= 1'b1;
                        end else begin
                            key_reg <= cfg_key;
                            iv_reg <= cfg_iv;
                            counter_reg <= cfg_counter;
                            num_blocks_reg <= cfg_num_blocks[8:0];
                            mode_reg <= cfg_mode;
                            decrypt_reg <= cfg_decrypt;
                            block_index <= 8'b0;
                            chain_reg <= cfg_iv;
                            busy <= 1'b1;
                            state <= ST_READ_WORD0;
                        end
                    end
                end
                ST_READ_WORD0: state <= ST_READ_WORD1;
                ST_READ_WORD1: begin
                    block_input[127:96] <= mem_o_data;
                    state <= ST_READ_WORD2;
                end
                ST_READ_WORD2: begin
                    block_input[95:64] <= mem_o_data;
                    state <= ST_READ_WORD3;
                end
                ST_READ_WORD3: begin
                    block_input[63:32] <= mem_o_data;
                    state <= ST_CAPTURE_WORD3;
                end
                ST_CAPTURE_WORD3: begin
                    block_input[31:0] <= mem_o_data;
                    state <= ST_START_AES;
                end
                ST_START_AES: state <= ST_WAIT_AES;
                ST_WAIT_AES: begin
                    if (aes_done) begin
                        case (mode_reg)
                            3'b000: begin
                                block_output <= aes_data_out;
                            end
                            3'b001: begin
                                if (decrypt_reg) begin
                                    block_output <= aes_data_out ^ chain_reg;
                                    chain_reg <= block_input;
                                end else begin
                                    block_output <= aes_data_out;
                                    chain_reg <= aes_data_out;
                                end
                            end
                            3'b010: begin
                                if (decrypt_reg) begin
                                    block_output <= aes_data_out ^ chain_reg;
                                    chain_reg <= (aes_data_out ^ chain_reg) ^ block_input;
                                end else begin
                                    block_output <= aes_data_out;
                                    chain_reg <= block_input ^ aes_data_out;
                                end
                            end
                            3'b011: begin
                                block_output <= block_input ^ aes_data_out;
                                if (decrypt_reg)
                                    chain_reg <= block_input;
                                else
                                    chain_reg <= block_input ^ aes_data_out;
                            end
                            3'b100: begin
                                block_output <= block_input ^ aes_data_out;
                                chain_reg <= aes_data_out;
                            end
                            3'b101: begin
                                block_output <= block_input ^ aes_data_out;
                                counter_reg <= counter_reg + 1'b1;
                            end
                            default: begin
                                block_output <= 128'b0;
                            end
                        endcase
                        state <= ST_WRITE_WORD0;
                    end
                end
                ST_WRITE_WORD0: state <= ST_WRITE_WORD1;
                ST_WRITE_WORD1: state <= ST_WRITE_WORD2;
                ST_WRITE_WORD2: state <= ST_WRITE_WORD3;
                ST_WRITE_WORD3: begin
                    blocks_done <= blocks_done + 1'b1;
                    if ({1'b0, block_index} + 9'd1 >= num_blocks_reg) begin
                        busy <= 1'b0;
                        done <= 1'b1;
                        state <= ST_IDLE;
                    end else begin
                        block_index <= block_index + 1'b1;
                        state <= ST_READ_WORD0;
                    end
                end
                default: begin
                    state <= ST_IDLE;
                    busy <= 1'b0;
                end
            endcase
        end
    end

endmodule
