`timescale 1ns/1ps
module sar_channel #(
    parameter int unsigned STAGE1_BITS = 7,
    parameter int unsigned STAGE2_BITS = 7,
    parameter int unsigned REDUNDANCY_BITS = 1,
    parameter int unsigned RDA_BITS = 8,
    parameter int unsigned OUT_BITS = STAGE1_BITS + STAGE2_BITS - REDUNDANCY_BITS
) (
    input  logic                     clk,
    input  logic                     rst_n,
    input  logic                     start,
    input  logic                     cmp1,
    input  logic                     cmp2,
    input  logic                     rda_cmp,
    output logic                     busy,
    output logic                     done,
    output logic                     sample_pulse,
    output logic                     sar1_active,
    output logic                     sar2_active,
    output logic                     sar1_done,
    output logic                     sar2_done,
    output logic [STAGE1_BITS-1:0]    sar1_code,
    output logic [STAGE2_BITS-1:0]    sar2_code,
    output logic [STAGE1_BITS-1:0]    sar1_dac_code,
    output logic [STAGE2_BITS-1:0]    sar2_dac_code,
    output logic [RDA_BITS-1:0]       rda_code,
    output logic [1:0]               rda_step,
    output logic [OUT_BITS-1:0]       code_out
);

    localparam int unsigned SAR2_TRIM_BITS =
        (STAGE2_BITS > REDUNDANCY_BITS) ? (STAGE2_BITS - REDUNDANCY_BITS) : 1;

    typedef enum logic [2:0] {
        C_IDLE,
        C_SAMPLE,
        C_SAR1,
        C_RDA,
        C_SAR2,
        C_RESET,
        C_DONE
    } cstate_t;

    cstate_t state;

    logic sar1_start;
    logic sar2_start;
    logic rda_start;

    logic sar1_busy;
    logic sar2_busy;
    logic rda_busy;
    logic rda_done;

    logic [SAR2_TRIM_BITS-1:0] sar2_trim;
    logic [OUT_BITS-1:0] combined;

    sar_core #(
        .BITS(STAGE1_BITS)
    ) u_sar1 (
        .clk(clk),
        .rst_n(rst_n),
        .start(sar1_start),
        .cmp(cmp1),
        .busy(sar1_busy),
        .done(sar1_done),
        .code(sar1_code),
        .dac_code(sar1_dac_code),
        .phase_set(),
        .phase_eval()
    );

    sar_core #(
        .BITS(STAGE2_BITS)
    ) u_sar2 (
        .clk(clk),
        .rst_n(rst_n),
        .start(sar2_start),
        .cmp(cmp2),
        .busy(sar2_busy),
        .done(sar2_done),
        .code(sar2_code),
        .dac_code(sar2_dac_code),
        .phase_set(),
        .phase_eval()
    );

    rda_controller #(
        .RDA_BITS(RDA_BITS),
        .RDA_INIT({2'b11, {RDA_BITS-2{1'b0}}})
    ) u_rda (
        .clk(clk),
        .rst_n(rst_n),
        .start(rda_start),
        .rda_cmp(rda_cmp),
        .busy(rda_busy),
        .done(rda_done),
        .scc_code(rda_code),
        .step(rda_step)
    );

    assign sar1_active = sar1_busy;
    assign sar2_active = sar2_busy;
    assign busy = (state != C_IDLE);

    assign sar2_trim = sar2_code[SAR2_TRIM_BITS-1:0];
    assign combined = {sar1_code, sar2_trim};

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state        <= C_IDLE;
            sample_pulse <= 1'b0;
            sar1_start   <= 1'b0;
            sar2_start   <= 1'b0;
            rda_start    <= 1'b0;
            done         <= 1'b0;
            code_out     <= '0;
        end else begin
            sample_pulse <= 1'b0;
            sar1_start   <= 1'b0;
            sar2_start   <= 1'b0;
            rda_start    <= 1'b0;
            done         <= 1'b0;

            case (state)
                C_IDLE: begin
                    if (start) begin
                        state <= C_SAMPLE;
                    end
                end
                C_SAMPLE: begin
                    sample_pulse <= 1'b1;
                    sar1_start <= 1'b1;
                    state <= C_SAR1;
                end
                C_SAR1: begin
                    if (sar1_done) begin
                        rda_start <= 1'b1;
                        state <= C_RDA;
                    end
                end
                C_RDA: begin
                    if (rda_done) begin
                        sar2_start <= 1'b1;
                        state <= C_SAR2;
                    end
                end
                C_SAR2: begin
                    if (sar2_done) begin
                        code_out <= combined;
                        state <= C_RESET;
                    end
                end
                C_RESET: begin
                    state <= C_DONE;
                end
                C_DONE: begin
                    done <= 1'b1;
                    state <= C_IDLE;
                end
                default: state <= C_IDLE;
            endcase
        end
    end
endmodule
