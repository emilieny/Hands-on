`timescale 1ns/1ps

module tb_semana06_aes_engine;

    logic sys_clk = 1'b0;
    logic mem_clk = 1'b0;
    logic rst_n = 1'b0;
    logic mem_sel_aes = 1'b0;
    logic [9:0] ext_addr = 10'b0;
    logic [31:0] ext_data_in = 32'b0;
    logic ext_wr_en = 1'b0;
    logic [31:0] ext_data_out;
    logic [9:0] aes_addr;
    logic [31:0] aes_data_in;
    logic aes_wr_en;
    logic [31:0] aes_data_out;
    logic start = 1'b0;
    logic [127:0] cfg_key = 128'b0;
    logic [127:0] cfg_iv = 128'b0;
    logic [63:0] cfg_counter = 64'b0;
    logic [31:0] cfg_num_blocks = 32'b0;
    logic [2:0] cfg_mode = 3'b0;
    logic cfg_decrypt = 1'b0;
    logic busy;
    logic done;
    logic error;
    logic [8:0] blocks_done;
    int error_count = 0;
    logic [127:0] observed_block;
    logic ref_start = 1'b0;
    logic ref_decrypt = 1'b0;
    logic [127:0] ref_key = 128'b0;
    logic [127:0] ref_data_in = 128'b0;
    logic [127:0] ref_data_out;
    logic ref_busy;
    logic ref_done;
    logic [127:0] source_blocks [0:255];
    logic [127:0] expected_ciphertext [0:255];

    always #0.25 sys_clk = ~sys_clk;
    always #2.5 mem_clk = ~mem_clk;

    minisoc_memory memory_dut (
        .mem_clk(mem_clk),
        .mem_i_addr(ext_addr),
        .mem_i_data(ext_data_in),
        .mem_i_wr_en(ext_wr_en),
        .mem_o_data(ext_data_out),
        .mem_sel_aes(mem_sel_aes),
        .aes_mem_clk(sys_clk),
        .aes_mem_i_addr(aes_addr),
        .aes_mem_i_data(aes_data_in),
        .aes_mem_i_wr_en(aes_wr_en),
        .aes_mem_o_data(aes_data_out)
    );

    minisoc_aes_top aes_engine (
        .sys_clk(sys_clk),
        .rst_n(rst_n),
        .start(start),
        .cfg_key(cfg_key),
        .cfg_iv(cfg_iv),
        .cfg_counter(cfg_counter),
        .cfg_num_blocks(cfg_num_blocks),
        .cfg_mode(cfg_mode),
        .cfg_decrypt(cfg_decrypt),
        .busy(busy),
        .done(done),
        .error(error),
        .blocks_done(blocks_done),
        .mem_addr(aes_addr),
        .mem_i_data(aes_data_in),
        .mem_wr_en(aes_wr_en),
        .mem_o_data(aes_data_out)
    );

    minisoc_aes_dp reference_dp (
        .clk(sys_clk),
        .reset(!rst_n),
        .start(ref_start),
        .decrypt(ref_decrypt),
        .key(ref_key),
        .data_in(ref_data_in),
        .data_out(ref_data_out),
        .busy(ref_busy),
        .done(ref_done)
    );

    initial begin
        $fsdbDumpfile("waves_semana06_aes_engine.fsdb");
        $fsdbDumpvars(0, tb_semana06_aes_engine);
    end

    task automatic write_block(input integer block_number, input logic [127:0] value);
        begin
            @(negedge mem_clk);
            mem_sel_aes = 1'b0;
            ext_wr_en = 1'b1;
            ext_addr = block_number * 4;
            ext_data_in = value[127:96];
            @(negedge mem_clk);
            ext_addr = block_number * 4 + 1;
            ext_data_in = value[95:64];
            @(negedge mem_clk);
            ext_addr = block_number * 4 + 2;
            ext_data_in = value[63:32];
            @(negedge mem_clk);
            ext_addr = block_number * 4 + 3;
            ext_data_in = value[31:0];
            @(negedge mem_clk);
            ext_wr_en = 1'b0;
        end
    endtask

    task automatic read_block(input integer block_number, output logic [127:0] value);
        begin
            @(negedge mem_clk);
            mem_sel_aes = 1'b0;
            ext_wr_en = 1'b0;
            ext_addr = block_number * 4;
            @(posedge mem_clk);
            #0.1;
            value[127:96] = ext_data_out;
            @(negedge mem_clk);
            ext_addr = block_number * 4 + 1;
            @(posedge mem_clk);
            #0.1;
            value[95:64] = ext_data_out;
            @(negedge mem_clk);
            ext_addr = block_number * 4 + 2;
            @(posedge mem_clk);
            #0.1;
            value[63:32] = ext_data_out;
            @(negedge mem_clk);
            ext_addr = block_number * 4 + 3;
            @(posedge mem_clk);
            #0.1;
            value[31:0] = ext_data_out;
        end
    endtask

    task automatic run_engine(
        input logic [31:0] num_blocks,
        input logic [2:0] mode,
        input logic decrypt,
        input logic [127:0] key,
        input logic [127:0] iv,
        input logic [63:0] counter,
        input logic expected_error
    );
        int timeout_cycles;
        begin
            cfg_num_blocks = num_blocks;
            cfg_mode = mode;
            cfg_decrypt = decrypt;
            cfg_key = key;
            cfg_iv = iv;
            cfg_counter = counter;
            mem_sel_aes = 1'b1;
            @(negedge sys_clk);
            start = 1'b1;
            @(negedge sys_clk);
            start = 1'b0;

            timeout_cycles = 0;
            while (!done && timeout_cycles < 7000) begin
                @(posedge sys_clk);
                #0.1;
                timeout_cycles++;
            end

            if (!done || busy) begin
                $error("[ERRO timeout] mode=%0d decrypt=%b blocks=%0d",
                       mode, decrypt, num_blocks);
                error_count++;
            end
            if (error !== expected_error) begin
                $error("[ERRO status ERROR] obtido=%b esperado=%b", error, expected_error);
                error_count++;
            end
            if (blocks_done !== num_blocks[8:0]) begin
                $error("[ERRO blocks_done] obtido %0d; esperado %0d",
                       blocks_done, num_blocks);
                error_count++;
            end
            mem_sel_aes = 1'b0;
            repeat (2) @(posedge mem_clk);
        end
    endtask

    task automatic reference_aes(
        input logic [127:0] key,
        input logic [127:0] data,
        input logic decrypt,
        output logic [127:0] result
    );
        int timeout_cycles;
        begin
            ref_key = key;
            ref_data_in = data;
            ref_decrypt = decrypt;
            @(negedge sys_clk);
            ref_start = 1'b1;
            @(negedge sys_clk);
            ref_start = 1'b0;
            timeout_cycles = 0;
            while (!ref_done && timeout_cycles < 20) begin
                @(posedge sys_clk);
                #0.1;
                timeout_cycles++;
            end
            if (!ref_done) begin
                $error("[ERRO timeout] datapath de referencia nao terminou");
                error_count++;
            end
            result = ref_data_out;
        end
    endtask

    task automatic run_mode_count(
        input logic [2:0] mode,
        input integer num_blocks,
        input logic [127:0] key,
        input logic [127:0] iv,
        input logic [63:0] initial_counter
    );
        logic [127:0] chain;
        logic [127:0] aes_result;
        logic [63:0] counter_value;
        begin
            for (int block_number = 0; block_number < num_blocks; block_number++) begin
                if (mode == 3'b001 && block_number == 0)
                    source_blocks[block_number] = 128'h6bc1bee22e409f96e93d7e117393172a;
                else if (mode == 3'b001 && block_number == 1)
                    source_blocks[block_number] = 128'hae2d8a571e03ac9c9eb76fac45af8e51;
                else if (block_number == 0)
                    source_blocks[block_number] = 128'h00112233445566778899aabbccddeeff;
                else
                    source_blocks[block_number] =
                        128'h00112233445566778899aabbccddeeff ^
                        {120'b0, block_number[7:0]};
            end

            chain = iv;
            counter_value = initial_counter;
            for (int block_number = 0; block_number < num_blocks; block_number++) begin
                case (mode)
                    3'b000: begin
                        reference_aes(key, source_blocks[block_number], 1'b0, aes_result);
                        expected_ciphertext[block_number] = aes_result;
                    end
                    3'b001: begin
                        reference_aes(
                            key, source_blocks[block_number] ^ chain, 1'b0, aes_result
                        );
                        expected_ciphertext[block_number] = aes_result;
                        chain = aes_result;
                    end
                    3'b101: begin
                        reference_aes(
                            key, iv ^ {64'b0, counter_value}, 1'b0, aes_result
                        );
                        expected_ciphertext[block_number] =
                            source_blocks[block_number] ^ aes_result;
                        counter_value = counter_value + 1'b1;
                    end
                    default: begin
                        expected_ciphertext[block_number] = 128'b0;
                    end
                endcase
            end

            for (int block_number = 0; block_number < num_blocks; block_number++)
                write_block(block_number, source_blocks[block_number]);
            run_engine(
                num_blocks, mode, 1'b0, key, iv, initial_counter, 1'b0
            );
            for (int block_number = 0; block_number < num_blocks; block_number++) begin
                read_block(block_number, observed_block);
                if (observed_block !== expected_ciphertext[block_number]) begin
                    $error("[ERRO encrypt mode=%0d block=%0d] got %h expected %h",
                           mode, block_number, observed_block,
                           expected_ciphertext[block_number]);
                    error_count++;
                end
            end

            for (int block_number = 0; block_number < num_blocks; block_number++)
                write_block(block_number, expected_ciphertext[block_number]);
            run_engine(
                num_blocks, mode, 1'b1, key, iv, initial_counter, 1'b0
            );
            for (int block_number = 0; block_number < num_blocks; block_number++) begin
                read_block(block_number, observed_block);
                if (observed_block !== source_blocks[block_number]) begin
                    $error("[ERRO decrypt mode=%0d block=%0d] got %h expected %h",
                           mode, block_number, observed_block, source_blocks[block_number]);
                    error_count++;
                end
            end

            $display("PASS mode=%0d blocks=%0d encrypt/decrypt", mode, num_blocks);
        end
    endtask

    initial begin
        rst_n = 1'b0;
        repeat (4) @(posedge sys_clk);
        rst_n = 1'b1;

        run_mode_count(
            3'b000, 1, 128'h000102030405060708090a0b0c0d0e0f, 128'b0, 64'b0
        );
        run_mode_count(
            3'b000, 2, 128'h000102030405060708090a0b0c0d0e0f, 128'b0, 64'b0
        );
        run_mode_count(
            3'b000, 256, 128'h000102030405060708090a0b0c0d0e0f, 128'b0, 64'b0
        );
        run_mode_count(
            3'b001, 1, 128'h2b7e151628aed2a6abf7158809cf4f3c,
            128'h000102030405060708090a0b0c0d0e0f, 64'b0
        );
        run_mode_count(
            3'b001, 2, 128'h2b7e151628aed2a6abf7158809cf4f3c,
            128'h000102030405060708090a0b0c0d0e0f, 64'b0
        );
        run_mode_count(
            3'b001, 256, 128'h2b7e151628aed2a6abf7158809cf4f3c,
            128'h000102030405060708090a0b0c0d0e0f, 64'b0
        );
        run_mode_count(
            3'b101, 1, 128'h000102030405060708090a0b0c0d0e0f,
            128'h00112233445566778899aabbccddeeff, 64'b0
        );
        run_mode_count(
            3'b101, 2, 128'h000102030405060708090a0b0c0d0e0f,
            128'h00112233445566778899aabbccddeeff, 64'b0
        );
        run_mode_count(
            3'b101, 256, 128'h000102030405060708090a0b0c0d0e0f,
            128'h00112233445566778899aabbccddeeff, 64'b0
        );

        // Invalid block count must terminate with ERROR and no memory processing.
        run_engine(32'd0, 3'b000, 1'b0, 128'b0, 128'b0, 64'b0, 1'b1);
        if (!error || blocks_done != 0) begin
            $error("[ERRO invalid config] error=%b blocks_done=%0d", error, blocks_done);
            error_count++;
        end

        if (error_count == 0)
            $display("STATUS FINAL: PASS - memoria e AES engine passaram.");
        else
            $display("STATUS FINAL: FAIL - %0d erro(s) encontrado(s).", error_count);
        $finish;
    end

endmodule
