`timescale 1ns/1ps

module minisoc_pll_mock (
    input  logic       clk_ref,
    input  logic       rst_n,
    input  logic       enable,
    input  logic [1:0] div_sel,
    output logic       sys_clk,
    output logic       locked
);

    logic [3:0] lfsr;
    logic [4:0] lock_count;
    logic [3:0] lock_target;
    logic [2:0] div_count;
    logic [1:0] div_sel_d;
    logic       divided_clk;

    always_ff @(posedge clk_ref or negedge rst_n) begin
        if (!rst_n) begin
            lfsr <= 4'b1011;
            lock_count <= 5'b0;
            lock_target <= 4'd8;
            locked <= 1'b0;
        end else if (!enable) begin
            lfsr <= 4'b1011;
            lock_count <= 5'b0;
            lock_target <= 4'd8;
            locked <= 1'b0;
        end else if (!locked) begin
            lfsr <= {lfsr[2:0], lfsr[3] ^ lfsr[2]};
            if (lock_count == 5'b0)
                lock_target <= 4'd4 + {1'b0, lfsr[2:0]};
            if (lock_count >= lock_target) begin
                locked <= 1'b1;
                lock_count <= lock_count;
            end else begin
                lock_count <= lock_count + 1'b1;
            end
        end
    end

    always_ff @(posedge clk_ref or negedge rst_n) begin
        if (!rst_n) begin
            div_count <= 3'b0;
            div_sel_d <= 2'b0;
            divided_clk <= 1'b0;
        end else if (!enable || !locked || div_sel != div_sel_d) begin
            div_count <= 3'b0;
            div_sel_d <= div_sel;
            divided_clk <= 1'b0;
        end else begin
            case (div_sel)
                2'b01: begin
                    divided_clk <= ~divided_clk;
                end
                2'b10: begin
                    if (div_count == 3'd1) begin
                        div_count <= 3'b0;
                        divided_clk <= ~divided_clk;
                    end else begin
                        div_count <= div_count + 1'b1;
                    end
                end
                2'b11: begin
                    if (div_count == 3'd3) begin
                        div_count <= 3'b0;
                        divided_clk <= ~divided_clk;
                    end else begin
                        div_count <= div_count + 1'b1;
                    end
                end
                default: begin
                    div_count <= 3'b0;
                    divided_clk <= 1'b0;
                end
            endcase
        end
    end

    always_comb begin
        if (enable && locked) begin
            if (div_sel == 2'b00)
                sys_clk = clk_ref;
            else
                sys_clk = divided_clk;
        end else begin
            sys_clk = 1'b0;
        end
    end

endmodule
