`timescale 1ns/1ps
module sar_core #(
    parameter int unsigned BITS = 7
) (
    input  logic                 clk,
    input  logic                 rst_n,
    input  logic                 start,
    input  logic                 cmp,
    output logic                 busy,
    output logic                 done,
    output logic [BITS-1:0]       code,
    output logic [BITS-1:0]       dac_code,
    output logic                 phase_set,
    output logic                 phase_eval
);

    localparam logic [BITS-1:0] MASK_MSB = {1'b1, {BITS-1{1'b0}}};

    typedef enum logic [1:0] {S_IDLE, S_SET, S_EVAL, S_DONE} state_t;
    state_t state;

    logic [BITS-1:0]  trial_code;
    logic [BITS-1:0]  mask;

    assign phase_set  = (state == S_SET);
    assign phase_eval = (state == S_EVAL);

    always @* begin
        trial_code = code | mask;
        if (state == S_SET || state == S_EVAL) begin
            dac_code = trial_code;
        end else begin
            dac_code = code;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state      <= S_IDLE;
            busy       <= 1'b0;
            done       <= 1'b0;
            code       <= '0;
            mask       <= '0;
        end else begin
            done <= 1'b0;
            case (state)
                S_IDLE: begin
                    busy <= 1'b0;
                    if (start) begin
                        code       <= '0;
                        mask       <= MASK_MSB;
                        state      <= S_SET;
                        busy       <= 1'b1;
                    end
                end
                S_SET: begin
                    state      <= S_EVAL;
                end
                S_EVAL: begin
                    if (cmp) begin
                        code <= trial_code;
                    end
                    if (mask == {{(BITS-1){1'b0}}, 1'b1}) begin
                        state <= S_DONE;
                    end else begin
                        mask  <= (mask >> 1);
                        state <= S_SET;
                    end
                end
                S_DONE: begin
                    busy  <= 1'b0;
                    done  <= 1'b1;
                    state <= S_IDLE;
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
