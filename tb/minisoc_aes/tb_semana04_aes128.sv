`timescale 1ns/1ps

module tb_semana04_aes128;

    logic clk = 1'b0;
    logic reset;
    logic start;
    logic decrypt;
    logic [127:0] key;
    logic [127:0] data_in;
    logic [127:0] data_out;
    logic busy;
    logic done;
    int error_count = 0;
    logic [1407:0] round_keys;

    minisoc_aes_key_exp key_exp_check (
        .key_in(key),
        .round_keys(round_keys)
    );

    always #5 clk = ~clk;

    minisoc_aes_dp dut (
        .clk(clk),
        .reset(reset),
        .start(start),
        .decrypt(decrypt),
        .key(key),
        .data_in(data_in),
        .data_out(data_out),
        .busy(busy),
        .done(done)
    );

    initial begin
        $fsdbDumpfile("waves_semana04_aes128.fsdb");
        $fsdbDumpvars(0, tb_semana04_aes128);
    end

    task automatic run_vector(
        input logic [127:0] vector_key,
        input logic [127:0] plaintext,
        input logic [127:0] ciphertext
    );
        begin
            key = vector_key;
            data_in = plaintext;
            decrypt = 1'b0;
            
// Aciona start longe da borda ativa para evitar condição de corrida.
            @(negedge clk);
            start = 1'b1;
            @(negedge clk);
            start = 1'b0;
            repeat (20) begin
                @(posedge clk);
                #1;
                if (done)
                    break;
            end
            if (!done) begin
                $error("[ERRO timeout] cifragem nao sinalizou done");
                error_count++;
            end
            if (data_out !== ciphertext) begin
                $error("[ERRO cifragem] obtido %h; esperado %h", data_out, ciphertext);
                error_count++;
            end

            data_in = ciphertext;
            decrypt = 1'b1;
            @(negedge clk);
            start = 1'b1;
            @(negedge clk);
            start = 1'b0;
            repeat (20) begin
                @(posedge clk);
                #1;
                if (done)
                    break;
            end
            if (!done) begin
                $error("[ERRO timeout] decriptacao nao sinalizou done");
                error_count++;
            end
            if (data_out !== plaintext) begin
                $error("[ERRO decriptacao] obtido %h; esperado %h", data_out, plaintext);
                error_count++;
            end
        end
    endtask

    initial begin
        reset = 1'b1;
        start = 1'b0;
        decrypt = 1'b0;
        key = 128'h0;
        data_in = 128'h0;
        repeat (2) @(posedge clk);
        reset = 1'b0;

        key = 128'h000102030405060708090a0b0c0d0e0f;
        #1;
        if (round_keys[1407:1280] !== 128'h000102030405060708090a0b0c0d0e0f)
            $error("[ERRO K0] obtido %h", round_keys[1407:1280]);
        if (round_keys[1279:1152] !== 128'hd6aa74fdd2af72fadaa678f1d6ab76fe)
            $error("[ERRO K1] obtido %h", round_keys[1279:1152]);

        run_vector(
            128'h000102030405060708090a0b0c0d0e0f,
            128'h00112233445566778899aabbccddeeff,
            128'h69c4e0d86a7b0430d8cdb78070b4c55a
        );
        run_vector(
            128'h2b7e151628aed2a6abf7158809cf4f3c,
            128'h3243f6a8885a308d313198a2e0370734,
            128'h3925841d02dc09fbdc118597196a0b32
        );

        if (error_count == 0)
            $display("STATUS FINAL: PASS - AES-128 cifragem e decriptacao passaram.");
        else
            $display("STATUS FINAL: FAIL - %0d erro(s) encontrado(s).", error_count);
        $finish;
    end

endmodule
