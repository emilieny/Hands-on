`timescale 1ns/1ps

module tb_semana05_spi_pll;

    logic clk = 1'b0;
    logic rst_n = 1'b0;
    logic spi_sclk = 1'b0;
    logic spi_cs_n = 1'b1;
    logic spi_mosi = 1'b0;
    logic spi_miso;
    logic [127:0] cfg_key;
    logic [127:0] cfg_iv;
    logic [63:0] cfg_counter;
    logic [31:0] cfg_num_blocks;
    logic aes_start;
    logic aes_decrypt;
    logic [2:0] aes_mode;
    logic mem_sel_aes;
    logic pll_enable;
    logic [1:0] pll_div_sel;
    logic pll_locked;
    logic sys_clk;
    logic aes_busy = 1'b1;
    logic aes_done = 1'b0;
    logic aes_error = 1'b1;
    logic [8:0] aes_blocks_done = 9'h012;
    logic [39:0] rx_frame;
    int start_pulse_count = 0;
    int error_count = 0;

    always #0.25 clk = ~clk;
    always @(posedge clk)
        if (aes_start)
            start_pulse_count++;

    minisoc_spi spi_dut (
        .clk(clk),
        .rst_n(rst_n),
        .spi_sclk(spi_sclk),
        .spi_cs_n(spi_cs_n),
        .spi_mosi(spi_mosi),
        .spi_miso(spi_miso),
        .cfg_key(cfg_key),
        .cfg_iv(cfg_iv),
        .cfg_counter(cfg_counter),
        .cfg_num_blocks(cfg_num_blocks),
        .aes_start(aes_start),
        .aes_decrypt(aes_decrypt),
        .aes_mode(aes_mode),
        .aes_busy(aes_busy),
        .aes_done(aes_done),
        .aes_error(aes_error),
        .aes_blocks_done(aes_blocks_done),
        .mem_sel_aes(mem_sel_aes),
        .pll_enable(pll_enable),
        .pll_div_sel(pll_div_sel),
        .pll_locked(pll_locked)
    );

    minisoc_pll_mock pll_dut (
        .clk_ref(clk),
        .rst_n(rst_n),
        .enable(pll_enable),
        .div_sel(pll_div_sel),
        .sys_clk(sys_clk),
        .locked(pll_locked)
    );

    initial begin
        $fsdbDumpfile("waves_semana05_spi_pll.fsdb");
        $fsdbDumpvars(0, tb_semana05_spi_pll);
    end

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

    task automatic check_register(
        input logic [5:0] addr,
        input logic [31:0] expected,
        input logic [8*24-1:0] name
    );
        logic [31:0] actual;
        begin
            read_reg(addr, actual);
            if (actual !== expected) begin
                $error("[ERRO %0s] obtido %h; esperado %h", name, actual, expected);
                error_count++;
            end
        end
    endtask

    task automatic report_group(
        input string group_name,
        input integer errors_before
    );
        begin
            if (error_count == errors_before)
                $display("[PASS] %s", group_name);
            else
                $display("[FAIL] %s - %0d erro(s)",
                         group_name, error_count - errors_before);
        end
    endtask

    initial begin
        logic [31:0] read_value;
        integer errors_before;
        $display("");
        $display("============================================================");
        $display(" SEMANA 05 | SPI, banco de registradores e PLL mock");
        $display("============================================================");

        rst_n = 1'b0;
        repeat (4) @(posedge clk);
        rst_n = 1'b1;
        repeat (4) @(posedge clk);

        errors_before = error_count;
        write_reg(6'h00, 32'h0123_4567);
        write_reg(6'h01, 32'h89ab_cdef);
        write_reg(6'h02, 32'hfedc_ba98);
        write_reg(6'h03, 32'h7654_3210);
        check_register(6'h00, 32'h0123_4567, "KEY0");
        check_register(6'h01, 32'h89ab_cdef, "KEY1");
        check_register(6'h02, 32'hfedc_ba98, "KEY2");
        check_register(6'h03, 32'h7654_3210, "KEY3");
        report_group("KEY0-KEY3: escrita e leitura SPI", errors_before);

        errors_before = error_count;
        write_reg(6'h04, 32'h1111_2222);
        write_reg(6'h05, 32'h3333_4444);
        write_reg(6'h06, 32'h5555_6666);
        write_reg(6'h07, 32'h7777_8888);
        check_register(6'h04, 32'h1111_2222, "IV0");
        check_register(6'h05, 32'h3333_4444, "IV1");
        check_register(6'h06, 32'h5555_6666, "IV2");
        check_register(6'h07, 32'h7777_8888, "IV3");
        report_group("IV0-IV3: escrita e leitura SPI", errors_before);

        errors_before = error_count;
        write_reg(6'h08, 32'h0123_4567);
        write_reg(6'h09, 32'h89ab_cdef);
        write_reg(6'h0a, 32'h0000_0010);
        write_reg(6'h0b, 32'h0000_0017);
        write_reg(6'h0e, 32'h0000_000f);
        check_register(6'h08, 32'h0123_4567, "COUNTER_HI");
        check_register(6'h09, 32'h89ab_cdef, "COUNTER_LO");
        check_register(6'h0a, 32'h0000_0010, "NUM_BLOCKS");
        check_register(6'h0b, 32'h0000_0016, "AES_CONTROL");
        check_register(6'h0e, 32'h0000_000f, "SYSTEM_CONTROL");

        if (aes_decrypt !== 1'b1 || aes_mode !== 3'b101 ||
            start_pulse_count != 1) begin
            $error("[ERRO AES_CONTROL] decrypt=%b mode=%b start_count=%0d",
                   aes_decrypt, aes_mode, start_pulse_count);
            error_count++;
        end
        report_group("Registradores de configuracao: escrita/leitura",
                     errors_before);

        errors_before = error_count;
        write_reg(6'h0c, 32'hffff_ffff);
        check_register(6'h0c, 32'h0000_0095, "AES_STATUS_RO");
        write_reg(6'h0d, 32'hffff_ffff);
        check_register(6'h0d, 32'h0001_0000, "VERSION_RO");
        write_reg(6'h0f, 32'hffff_ffff);
        check_register(6'h0f, 32'h0000_0001, "SYSTEM_STATUS_RO");
        report_group("Registradores RO: escrita nao altera o valor",
                     errors_before);

        for (int div = 0; div < 4; div++) begin
            errors_before = error_count;
            write_reg(6'h0e, {28'b0, div[1:0], 1'b1, 1'b0});
            repeat (32) @(posedge clk);
            if (!pll_locked || sys_clk !== 1'b1 && sys_clk !== 1'b0) begin
                $error("[ERRO PLL] divisor %0d nao travou", div);
                error_count++;
            end
            read_reg(6'h0f, read_value);
            if (read_value !== 32'h0000_0001) begin
                $error("[ERRO PLL_STATUS] divisor %0d, status %h", div, read_value);
                error_count++;
            end
            write_reg(6'h0e, {28'b0, div[1:0], 1'b0, 1'b0});
            if (pll_locked !== 1'b0 || sys_clk !== 1'b0) begin
                $error("[ERRO PLL disable] divisor %0d nao bloqueou", div);
                error_count++;
            end
            report_group($sformatf("PLL divisor /%0d: lock/status/disable",
                                   1 << div), errors_before);
        end

        $display("------------------------------------------------------------");
        if (error_count == 0)
            $display("RESULTADO FINAL: PASS | 0 erros | Semana 05 concluida");
        else
            $display("RESULTADO FINAL: FAIL | %0d erro(s)", error_count);
        $display("============================================================");
        $finish;
    end

endmodule
