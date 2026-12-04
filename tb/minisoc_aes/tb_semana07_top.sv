`timescale 1ns/1ps

module tb_semana07_top;

    logic clk = 1'b0;
    logic rst_n = 1'b0;
    logic spi_sclk = 1'b0;
    logic spi_cs_n = 1'b1;
    logic spi_mosi = 1'b0;
    logic spi_miso;
    logic mem_clk = 1'b0;
    logic [31:0] mem_i_data = 32'b0;
    logic mem_i_wr_en = 1'b0;
    logic [9:0] mem_i_addr = 10'b0;
    logic [31:0] mem_o_data;
    logic [39:0] rx_frame;
    logic [31:0] status;
    logic [127:0] readback;
    int error_count = 0;
    int poll_count;

    localparam logic [127:0] TEST_KEY =
        128'h2b7e151628aed2a6abf7158809cf4f3c;
    localparam logic [127:0] TEST_IV =
        128'h000102030405060708090a0b0c0d0e0f;
    localparam logic [127:0] TEST_PLAINTEXT =
        128'h6bc1bee22e409f96e93d7e117393172a;
    localparam logic [127:0] EXPECTED_CIPHERTEXT =
        128'h7649abac8119b246cee98e9b12e9197d;

    always #0.25 clk = ~clk;
    always #5 mem_clk = ~mem_clk;

    minisoc_top dut (
        .clk(clk),
        .rst_n(rst_n),
        .spi_sclk(spi_sclk),
        .spi_cs_n(spi_cs_n),
        .spi_mosi(spi_mosi),
        .spi_miso(spi_miso),
        .mem_clk(mem_clk),
        .mem_i_data(mem_i_data),
        .mem_i_wr_en(mem_i_wr_en),
        .mem_i_addr(mem_i_addr),
        .mem_o_data(mem_o_data)
    );

    task automatic transfer_frame(
        input logic [39:0] tx_frame,
        output logic [39:0] received_frame
    );
        begin
            received_frame = 40'b0;
            spi_cs_n = 1'b0;
            for (int bit_index = 39; bit_index >= 0; bit_index--) begin
                spi_mosi = tx_frame[bit_index];
                #20;
                spi_sclk = 1'b1;
                #1;
                received_frame[bit_index] = spi_miso;
                #19;
                spi_sclk = 1'b0;
                #20;
            end
            spi_cs_n = 1'b1;
            #20;
        end
    endtask

    task automatic write_reg(input logic [5:0] addr, input logic [31:0] value);
        begin
            transfer_frame({1'b0, addr, 1'b0, value}, rx_frame);
            #5;
        end
    endtask

    task automatic read_reg(
        input logic [5:0] addr,
        output logic [31:0] value
    );
        logic [39:0] ignored_frame;
        begin
            transfer_frame({1'b1, addr, 1'b0, 32'b0}, ignored_frame);
            #5;
            transfer_frame({1'b1, 6'h3f, 1'b0, 32'b0}, rx_frame);
            value = rx_frame[31:0];
        end
    endtask

    task automatic write_memory_block(input logic [127:0] value);
        begin
            @(negedge mem_clk);
            mem_i_addr = 10'd0;
            mem_i_data = value[127:96];
            mem_i_wr_en = 1'b1;
            @(posedge mem_clk);
            @(negedge mem_clk);
            mem_i_addr = 10'd1;
            mem_i_data = value[95:64];
            @(posedge mem_clk);
            @(negedge mem_clk);
            mem_i_addr = 10'd2;
            mem_i_data = value[63:32];
            @(posedge mem_clk);
            @(negedge mem_clk);
            mem_i_addr = 10'd3;
            mem_i_data = value[31:0];
            @(posedge mem_clk);
            @(negedge mem_clk);
            mem_i_wr_en = 1'b0;
        end
    endtask

    task automatic read_memory_block(output logic [127:0] value);
        begin
            mem_i_wr_en = 1'b0;
            @(negedge mem_clk);
            mem_i_addr = 10'd0;
            @(posedge mem_clk);
            #0.1;
            value[127:96] = mem_o_data;
            @(negedge mem_clk);
            mem_i_addr = 10'd1;
            @(posedge mem_clk);
            #0.1;
            value[95:64] = mem_o_data;
            @(negedge mem_clk);
            mem_i_addr = 10'd2;
            @(posedge mem_clk);
            #0.1;
            value[63:32] = mem_o_data;
            @(negedge mem_clk);
            mem_i_addr = 10'd3;
            @(posedge mem_clk);
            #0.1;
            value[31:0] = mem_o_data;
        end
    endtask

    initial begin
        $fsdbDumpfile("waves_semana07_top.fsdb");
        $fsdbDumpvars(0, tb_semana07_top);

        $display("");
        $display("============================================================");
        $display(" SEMANA 07 | Integracao top-level: SPI -> AES -> memoria");
        $display("============================================================");

        repeat (4) @(posedge clk);
        rst_n = 1'b1;
        repeat (4) @(posedge clk);

        // Step 1: select the external memory interface.
        write_reg(6'h0e, 32'h0000_0000);

        // Step 2: load the plaintext through MEMORY DATA.
        write_memory_block(TEST_PLAINTEXT);

        // Steps 3-6: configure the AES key, CBC IV, and single-block length.
        write_reg(6'h00, TEST_KEY[127:96]);
        write_reg(6'h01, TEST_KEY[95:64]);
        write_reg(6'h02, TEST_KEY[63:32]);
        write_reg(6'h03, TEST_KEY[31:0]);
        write_reg(6'h04, TEST_IV[127:96]);
        write_reg(6'h05, TEST_IV[95:64]);
        write_reg(6'h06, TEST_IV[63:32]);
        write_reg(6'h07, TEST_IV[31:0]);
        write_reg(6'h0a, 32'd1);

        // Step 7: select CBC encryption without asserting START.
        write_reg(6'h0b, 32'h0000_0004);

        // Steps 8-9: enable the reference-clock PLL and poll LOCKED.
        write_reg(6'h0e, 32'h0000_0002);
        status = 32'b0;
        poll_count = 0;
        while (status[0] !== 1'b1 && poll_count < 20) begin
            read_reg(6'h0f, status);
            poll_count++;
        end
        if (status[0] !== 1'b1) begin
            $error("[FAIL] PLL nao indicou LOCKED dentro do limite");
            error_count++;
        end else
            $display("[PASS] PLL LOCKED");

        // Step 10: transfer memory ownership to the AES engine.
        write_reg(6'h0e, 32'h0000_0003);

        // Step 11: assert START after the configuration has been programmed.
        write_reg(6'h0b, 32'h0000_0005);

        // Step 12: poll DONE and reject any reported error.
        status = 32'b0;
        poll_count = 0;
        while (status[1] !== 1'b1 && poll_count < 100) begin
            read_reg(6'h0c, status);
            poll_count++;
        end
        if (status[1] !== 1'b1 || status[2] !== 1'b0) begin
            $error("[FAIL] AES status: DONE=%b ERROR=%b",
                   status[1], status[2]);
            error_count++;
        end else
            $display("[PASS] AES DONE, ERROR=0");

        // Step 13: return memory ownership to the external interface.
        write_reg(6'h0e, 32'h0000_0002);
        repeat (3) @(posedge mem_clk);

        // Step 14: read the output block and compare to the NIST CBC vector.
        read_memory_block(readback);
        if (readback !== EXPECTED_CIPHERTEXT) begin
            $error("[FAIL] CBC readback: got %h expected %h",
                   readback, EXPECTED_CIPHERTEXT);
            error_count++;
        end else
            $display("[PASS] CBC output read through MEMORY DATA: %h", readback);

        write_reg(6'h0e, 32'h0000_0000);
        $display("------------------------------------------------------------");
        if (error_count == 0)
            $display("RESULTADO FINAL: PASS | 0 erros | Semana 07");
        else
            $display("RESULTADO FINAL: FAIL | %0d erro(s)", error_count);
        $display("============================================================");
        $finish;
    end

endmodule
