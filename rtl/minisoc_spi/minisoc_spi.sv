`timescale 1ns/1ps

module minisoc_spi (
    input  logic         clk,
    input  logic         rst_n,
    input  logic         spi_sclk,
    input  logic         spi_cs_n,
    input  logic         spi_mosi,
    output logic         spi_miso,
    output logic [127:0] cfg_key,
    output logic [127:0] cfg_iv,
    output logic [63:0]  cfg_counter,
    output logic [31:0]  cfg_num_blocks,
    output logic         aes_start,
    output logic         aes_decrypt,
    output logic [2:0]   aes_mode,
    input  logic         aes_busy,
    input  logic         aes_done,
    input  logic         aes_error,
    input  logic [8:0]   aes_blocks_done,
    output logic         mem_sel_aes,
    output logic         pll_enable,
    output logic [1:0]   pll_div_sel,
    input  logic         pll_locked
);

    localparam logic [31:0] VERSION_VALUE = 32'h0001_0000;
    localparam logic [5:0]  NOP_ADDR = 6'h3f;

    logic [39:0] rx_shift;
    logic [39:0] completed_frame;
    logic [5:0] bit_count;
    logic [39:0] frame_spi;
    logic frame_toggle_spi;
    logic frame_sync_1;
    logic frame_sync_2;
    logic frame_toggle_seen;

    logic [31:0] read_data_hold_clk;
    logic read_response_toggle_clk;
    logic read_response_sync_1;
    logic read_response_sync_2;
    logic read_response_seen;
    logic [31:0] read_data_spi;
    logic return_phase_spi;

    logic [31:0] aes_control_rw;
    logic [31:0] system_control_rw;
    logic aes_busy_sync_1;
    logic aes_busy_sync_2;
    logic aes_done_sync_1;
    logic aes_done_sync_2;
    logic aes_error_sync_1;
    logic aes_error_sync_2;
    logic [8:0] aes_blocks_done_sync_1;
    logic [8:0] aes_blocks_done_sync_2;

    assign completed_frame = {rx_shift[38:0], spi_mosi};

    function automatic logic [31:0] read_register(input logic [5:0] addr);
        begin
            case (addr)
                6'h00: read_register = cfg_key[127:96];
                6'h01: read_register = cfg_key[95:64];
                6'h02: read_register = cfg_key[63:32];
                6'h03: read_register = cfg_key[31:0];
                6'h04: read_register = cfg_iv[127:96];
                6'h05: read_register = cfg_iv[95:64];
                6'h06: read_register = cfg_iv[63:32];
                6'h07: read_register = cfg_iv[31:0];
                6'h08: read_register = cfg_counter[63:32];
                6'h09: read_register = cfg_counter[31:0];
                6'h0a: read_register = cfg_num_blocks;
                6'h0b: read_register = aes_control_rw & 32'h0000_001e;
                6'h0c: read_register = {
                    20'b0, aes_blocks_done_sync_2,
                    aes_error_sync_2, aes_done_sync_2, aes_busy_sync_2
                };
                6'h0d: read_register = VERSION_VALUE;
                6'h0e: read_register = system_control_rw & 32'h0000_000f;
                6'h0f: read_register = {31'b0, pll_locked};
                default: read_register = 32'b0;
            endcase
        end
    endfunction

    // Capture one 40-bit Mode 0 frame. CS deassertion aborts a partial frame.
    always_ff @(posedge spi_sclk or posedge spi_cs_n or negedge rst_n) begin
        if (!rst_n) begin
            rx_shift <= 40'b0;
            bit_count <= 6'b0;
        end else if (spi_cs_n) begin
            rx_shift <= 40'b0;
            bit_count <= 6'b0;
        end else begin
            rx_shift <= {rx_shift[38:0], spi_mosi};
            if (bit_count == 6'd39)
                bit_count <= 6'b0;
            else
                bit_count <= bit_count + 1'b1;
        end
    end

    // Keep the completed frame stable while its toggle crosses into clk.
    always_ff @(posedge spi_sclk or negedge rst_n) begin
        if (!rst_n) begin
            frame_spi <= 40'b0;
            frame_toggle_spi <= 1'b0;
            return_phase_spi <= 1'b0;
        end else if (!spi_cs_n && bit_count == 6'd39) begin
            frame_spi <= completed_frame;
            frame_toggle_spi <= ~frame_toggle_spi;
            if (completed_frame[39] &&
                completed_frame[38:33] != NOP_ADDR)
                return_phase_spi <= 1'b1;
            else if (completed_frame[38:33] == NOP_ADDR &&
                     return_phase_spi)
                return_phase_spi <= 1'b0;
        end
    end

    // Synchronize the bundled frame and its event into the always-on domain.
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            frame_sync_1 <= 1'b0;
            frame_sync_2 <= 1'b0;
            frame_toggle_seen <= 1'b0;
            aes_busy_sync_1 <= 1'b0;
            aes_busy_sync_2 <= 1'b0;
            aes_done_sync_1 <= 1'b0;
            aes_done_sync_2 <= 1'b0;
            aes_error_sync_1 <= 1'b0;
            aes_error_sync_2 <= 1'b0;
            aes_blocks_done_sync_1 <= 9'b0;
            aes_blocks_done_sync_2 <= 9'b0;
            cfg_key <= 128'b0;
            cfg_iv <= 128'b0;
            cfg_counter <= 64'b0;
            cfg_num_blocks <= 32'b0;
            aes_start <= 1'b0;
            aes_decrypt <= 1'b0;
            aes_mode <= 3'b0;
            aes_control_rw <= 32'b0;
            system_control_rw <= 32'b0;
            mem_sel_aes <= 1'b0;
            pll_enable <= 1'b0;
            pll_div_sel <= 2'b0;
            read_data_hold_clk <= 32'b0;
            read_response_toggle_clk <= 1'b0;
        end else begin
            frame_sync_1 <= frame_toggle_spi;
            frame_sync_2 <= frame_sync_1;
            aes_busy_sync_1 <= aes_busy;
            aes_busy_sync_2 <= aes_busy_sync_1;
            aes_done_sync_1 <= aes_done;
            aes_done_sync_2 <= aes_done_sync_1;
            aes_error_sync_1 <= aes_error;
            aes_error_sync_2 <= aes_error_sync_1;
            aes_blocks_done_sync_1 <= aes_blocks_done;
            aes_blocks_done_sync_2 <= aes_blocks_done_sync_1;
            aes_start <= 1'b0;

            if (frame_sync_2 != frame_toggle_seen) begin
                frame_toggle_seen <= frame_sync_2;
                if (frame_spi[32] == 1'b0) begin
                    if (frame_spi[39] == 1'b0) begin
                        case (frame_spi[38:33])
                            6'h00: cfg_key[127:96] <= frame_spi[31:0];
                            6'h01: cfg_key[95:64] <= frame_spi[31:0];
                            6'h02: cfg_key[63:32] <= frame_spi[31:0];
                            6'h03: cfg_key[31:0] <= frame_spi[31:0];
                            6'h04: cfg_iv[127:96] <= frame_spi[31:0];
                            6'h05: cfg_iv[95:64] <= frame_spi[31:0];
                            6'h06: cfg_iv[63:32] <= frame_spi[31:0];
                            6'h07: cfg_iv[31:0] <= frame_spi[31:0];
                            6'h08: cfg_counter[63:32] <= frame_spi[31:0];
                            6'h09: cfg_counter[31:0] <= frame_spi[31:0];
                            6'h0a: cfg_num_blocks <= frame_spi[31:0];
                            6'h0b: begin
                                aes_control_rw <= {27'b0, frame_spi[4:1], 1'b0};
                                aes_mode <= frame_spi[4:2];
                                aes_decrypt <= frame_spi[1];
                                aes_start <= frame_spi[0];
                            end
                            6'h0e: begin
                                system_control_rw <= frame_spi[31:0] & 32'h0000_000f;
                                mem_sel_aes <= frame_spi[0];
                                pll_enable <= frame_spi[1];
                                pll_div_sel <= frame_spi[3:2];
                            end
                            default: begin
                            end
                        endcase
                    end else if (frame_spi[38:33] != NOP_ADDR) begin
                        read_data_hold_clk <= read_register(frame_spi[38:33]);
                        read_response_toggle_clk <= ~read_response_toggle_clk;
                    end
                end
            end
        end
    end

    // Synchronize returned register data before the DATA field of the next frame.
    always_ff @(posedge spi_sclk or negedge rst_n) begin
        if (!rst_n) begin
            read_response_sync_1 <= 1'b0;
            read_response_sync_2 <= 1'b0;
            read_response_seen <= 1'b0;
            read_data_spi <= 32'b0;
        end else begin
            read_response_sync_1 <= read_response_toggle_clk;
            read_response_sync_2 <= read_response_sync_1;
            if (read_response_sync_2 != read_response_seen) begin
                read_response_seen <= read_response_sync_2;
                read_data_spi <= read_data_hold_clk;
            end
        end
    end

    // In Mode 0, update MISO on falling edges; read data occupies frame bits 31:0.
    always_ff @(negedge spi_sclk or posedge spi_cs_n or negedge rst_n) begin
        if (rst_n == 1'b0)
            spi_miso <= 1'b0;
        else if (spi_cs_n == 1'b1)
            spi_miso <= 1'b0;
        else begin
            if (return_phase_spi && bit_count >= 6'd8)
                spi_miso <= read_data_spi[39-bit_count];
            else
                spi_miso <= 1'b0;
        end
    end

endmodule
