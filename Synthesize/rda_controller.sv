`timescale 1ns/1ps
module rda_controller #(
    parameter int unsigned RDA_BITS = 8,
    parameter logic [RDA_BITS-1:0] RDA_INIT = {2'b11, {RDA_BITS-2{1'b0}}}
) (
    input  logic                   clk,
    input  logic                   rst_n,
    input  logic                   start,
    input  logic                   rda_cmp,
    output logic                   busy,
    output logic                   done,
    output logic [RDA_BITS-1:0]     scc_code,
    output logic [1:0]             step
);

    typedef enum logic [1:0] {R_IDLE, R_STEP1, R_STEP2, R_STEP3} rstate_t;
    rstate_t state;

    logic pol_step1;
    logic [RDA_BITS-1:0] scc_inc;
    logic [RDA_BITS-1:0] scc_dec;

    assign step = state;

    always @* begin
        scc_inc = scc_code;
        if (scc_code != {RDA_BITS{1'b1}}) begin
            scc_inc = scc_code + 1'b1;
        end

        scc_dec = scc_code;
        if (scc_code != {RDA_BITS{1'b0}}) begin
            scc_dec = scc_code - 1'b1;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= R_IDLE;
            busy      <= 1'b0;
            done      <= 1'b0;
            scc_code  <= RDA_INIT;
            pol_step1 <= 1'b0;
        end else begin
            done <= 1'b0;
            case (state)
                R_IDLE: begin
                    busy <= 1'b0;
                    if (start) begin
                        state <= R_STEP1;
                        busy  <= 1'b1;
                    end
                end
                R_STEP1: begin
                    pol_step1 <= rda_cmp;
                    state <= R_STEP2;
                end
                R_STEP2: begin
                    state <= R_STEP3;
                end
                R_STEP3: begin
                    if (pol_step1 == rda_cmp) begin
                        scc_code <= scc_inc;
                    end else begin
                        scc_code <= scc_dec;
                    end
                    state <= R_IDLE;
                    busy  <= 1'b0;
                    done  <= 1'b1;
                end
                default: state <= R_IDLE;
            endcase
        end
    end
endmodule
