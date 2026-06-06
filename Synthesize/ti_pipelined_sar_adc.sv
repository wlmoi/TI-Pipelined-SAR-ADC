`timescale 1ns/1ps
// William Anthony: Architecture inspired by Li et al., IEEE SSCL 2026 (two-way TI pipelined-SAR ADC with RDA).
// This RTL models the digital control and background RDA loop, plus a digital background offset calibrator.
module ti_pipelined_sar_adc #(
    parameter int unsigned TI_CHANNELS = 2,
    parameter int unsigned STAGE1_BITS = 7,
    parameter int unsigned STAGE2_BITS = 7,
    parameter int unsigned REDUNDANCY_BITS = 1,
    parameter int unsigned RDA_BITS = 8,
    parameter int unsigned OUT_BITS = STAGE1_BITS + STAGE2_BITS - REDUNDANCY_BITS,
    parameter int unsigned CAL_W = OUT_BITS + 3,
    parameter bit CAL_ENABLE = 1'b1,
    parameter int unsigned CAL_SHIFT = 6,
    parameter int unsigned AVG_SHIFT = 6,
    parameter int unsigned CH_W = (TI_CHANNELS <= 1) ? 1 : $clog2(TI_CHANNELS)
) (
    input  logic                                     clk,
    input  logic                                     rst_n,
    input  logic [TI_CHANNELS-1:0]                   cmp1,
    input  logic [TI_CHANNELS-1:0]                   cmp2,
    input  logic [TI_CHANNELS-1:0]                   rda_cmp,
    output logic [OUT_BITS-1:0]                      adc_raw,
    output logic [OUT_BITS-1:0]                      adc_out,
    output logic                                     adc_valid,
    output logic [CH_W-1:0]                          adc_ch,
    output logic [TI_CHANNELS-1:0]                   ch_busy,
    output logic [TI_CHANNELS-1:0]                   dbg_sample,
    output logic [TI_CHANNELS-1:0]                   dbg_done,
    output logic [TI_CHANNELS-1:0] [STAGE1_BITS-1:0] dbg_sar1_code,
    output logic [TI_CHANNELS-1:0] [STAGE2_BITS-1:0] dbg_sar2_code,
    output logic [TI_CHANNELS-1:0] [STAGE1_BITS-1:0] dbg_sar1_dac,
    output logic [TI_CHANNELS-1:0] [STAGE2_BITS-1:0] dbg_sar2_dac,
    output logic [TI_CHANNELS-1:0] [RDA_BITS-1:0]    dbg_rda_code,
    output logic [TI_CHANNELS-1:0] [1:0]             dbg_rda_step,
    output logic [TI_CHANNELS-1:0] [CAL_W-1:0]        dbg_dc_offset,
    output logic [TI_CHANNELS-1:0]                   dbg_sar1_active,
    output logic [TI_CHANNELS-1:0]                   dbg_sar2_active,
    output logic [TI_CHANNELS-1:0]                   dbg_sar1_done,
    output logic [TI_CHANNELS-1:0]                   dbg_sar2_done
);

    localparam logic [OUT_BITS-1:0] OUT_MAX_VAL = {OUT_BITS{1'b1}};
    localparam int signed MID_CODE_S = 1 << (OUT_BITS - 1);

    logic [CH_W-1:0] rr_ptr;
    logic [TI_CHANNELS-1:0] ch_start;
    logic [TI_CHANNELS-1:0] ch_busy_i;
    logic [TI_CHANNELS-1:0] ch_done;
    logic [TI_CHANNELS-1:0] [OUT_BITS-1:0] ch_code_out;

    logic signed [CAL_W-1:0] avg_est;
    logic signed [CAL_W-1:0] offset_est [TI_CHANNELS];
    logic signed [CAL_W-1:0] cal_sample_signed;
    logic [CH_W-1:0]         cal_ch;
    logic                    cal_valid;

    assign ch_busy = ch_busy_i;
    assign dbg_done = ch_done;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rr_ptr <= '0;
        end else begin
            rr_ptr <= rr_ptr + 1'b1;
        end
    end

    always @* begin
        for (int unsigned i = 0; i < TI_CHANNELS; i = i + 1) begin
            ch_start[i] = 1'b0;
            if (rr_ptr == CH_W'(i)) begin
                ch_start[i] = ~ch_busy_i[i];
            end
        end
    end

    genvar gi;
    generate
        for (gi = 0; gi < TI_CHANNELS; gi = gi + 1) begin : gen_ch
            sar_channel #(
                .STAGE1_BITS(STAGE1_BITS),
                .STAGE2_BITS(STAGE2_BITS),
                .REDUNDANCY_BITS(REDUNDANCY_BITS),
                .RDA_BITS(RDA_BITS),
                .OUT_BITS(OUT_BITS)
            ) u_ch (
                .clk(clk),
                .rst_n(rst_n),
                .start(ch_start[gi]),
                .cmp1(cmp1[gi]),
                .cmp2(cmp2[gi]),
                .rda_cmp(rda_cmp[gi]),
                .busy(ch_busy_i[gi]),
                .done(ch_done[gi]),
                .sample_pulse(dbg_sample[gi]),
                .sar1_active(dbg_sar1_active[gi]),
                .sar2_active(dbg_sar2_active[gi]),
                .sar1_done(dbg_sar1_done[gi]),
                .sar2_done(dbg_sar2_done[gi]),
                .sar1_code(dbg_sar1_code[gi]),
                .sar2_code(dbg_sar2_code[gi]),
                .sar1_dac_code(dbg_sar1_dac[gi]),
                .sar2_dac_code(dbg_sar2_dac[gi]),
                .rda_code(dbg_rda_code[gi]),
                .rda_step(dbg_rda_step[gi]),
                .code_out(ch_code_out[gi])
            );
        end
    endgenerate

    logic [OUT_BITS-1:0] next_adc_raw;
    logic [OUT_BITS-1:0] next_adc_out;
    logic [CH_W-1:0]     next_adc_ch;
    logic               next_adc_valid;

    always @* begin
        next_adc_valid = 1'b0;
        next_adc_raw   = adc_raw;
        next_adc_out   = adc_out;
        next_adc_ch    = adc_ch;
        cal_valid       = 1'b0;
        cal_sample_signed = '0;
        cal_ch = '0;
        for (int unsigned i = 0; i < TI_CHANNELS; i = i + 1) begin
            if (ch_done[i]) begin
                logic signed [CAL_W-1:0] sample_signed_i;
                logic signed [CAL_W:0] corr_temp_i;
                logic [OUT_BITS-1:0] corr_sat_i;

                sample_signed_i = $signed({1'b0, ch_code_out[i]}) - $signed(MID_CODE_S);
                corr_temp_i = sample_signed_i - offset_est[i] + $signed(MID_CODE_S);

                if (corr_temp_i < 0) begin
                    corr_sat_i = '0;
                end else if (corr_temp_i > $signed({1'b0, OUT_MAX_VAL})) begin
                    corr_sat_i = OUT_MAX_VAL;
                end else begin
                    corr_sat_i = corr_temp_i[OUT_BITS-1:0];
                end

                next_adc_valid = 1'b1;
                next_adc_raw   = ch_code_out[i];
                next_adc_out   = CAL_ENABLE ? corr_sat_i : ch_code_out[i];
                next_adc_ch    = CH_W'(i);
                cal_valid       = 1'b1;
                cal_sample_signed = sample_signed_i;
                cal_ch = CH_W'(i);
            end
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            adc_valid <= 1'b0;
            adc_raw   <= '0;
            adc_out   <= '0;
            adc_ch    <= '0;
        end else begin
            adc_valid <= next_adc_valid;
            adc_raw   <= next_adc_raw;
            adc_out   <= next_adc_out;
            adc_ch    <= next_adc_ch;
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            avg_est <= '0;
            for (int unsigned i = 0; i < TI_CHANNELS; i = i + 1) begin
                offset_est[i] <= '0;
            end
        end else if (CAL_ENABLE && cal_valid) begin
            logic signed [CAL_W-1:0] delta_avg;
            logic signed [CAL_W-1:0] avg_next;
            int unsigned ch_idx;

            delta_avg = cal_sample_signed - avg_est;
            avg_next  = avg_est + (delta_avg >>> AVG_SHIFT);
            avg_est   <= avg_next;

            ch_idx = cal_ch;
            offset_est[ch_idx] <= offset_est[ch_idx] + ((cal_sample_signed - avg_est) >>> CAL_SHIFT);
        end
    end

    genvar gj;
    generate
        for (gj = 0; gj < TI_CHANNELS; gj = gj + 1) begin : gen_dbg_off
            assign dbg_dc_offset[gj] = offset_est[gj];
        end
    endgenerate
endmodule
