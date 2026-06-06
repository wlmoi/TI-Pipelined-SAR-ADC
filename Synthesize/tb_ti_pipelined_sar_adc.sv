`timescale 1ns/1ps
module tb_ti_pipelined_sar_adc;
    localparam int unsigned TI_CHANNELS = 2;
    localparam int unsigned STAGE1_BITS = 7;
    localparam int unsigned STAGE2_BITS = 7;
    localparam int unsigned REDUNDANCY_BITS = 1;
    localparam int unsigned RDA_BITS = 8;
    localparam int unsigned OUT_BITS = STAGE1_BITS + STAGE2_BITS - REDUNDANCY_BITS;
    localparam int unsigned CAL_W = OUT_BITS + 3;
    localparam int unsigned CH_W = (TI_CHANNELS <= 1) ? 1 : $clog2(TI_CHANNELS);

    logic clk;
    logic rst_n;

    logic [TI_CHANNELS-1:0] cmp1;
    logic [TI_CHANNELS-1:0] cmp2;
    logic [TI_CHANNELS-1:0] rda_cmp;

    logic [OUT_BITS-1:0] adc_raw;
    logic [OUT_BITS-1:0] adc_out;
    logic adc_valid;
    logic [CH_W-1:0] adc_ch;

    logic [TI_CHANNELS-1:0] dbg_sample;
    logic [TI_CHANNELS-1:0] dbg_done;
    logic [TI_CHANNELS-1:0][STAGE1_BITS-1:0] dbg_sar1_code;
    logic [TI_CHANNELS-1:0][STAGE2_BITS-1:0] dbg_sar2_code;
    logic [TI_CHANNELS-1:0][STAGE1_BITS-1:0] dbg_sar1_dac;
    logic [TI_CHANNELS-1:0][STAGE2_BITS-1:0] dbg_sar2_dac;
    logic [TI_CHANNELS-1:0][RDA_BITS-1:0] dbg_rda_code;
    logic [TI_CHANNELS-1:0][1:0] dbg_rda_step;
    logic [TI_CHANNELS-1:0][CAL_W-1:0] dbg_dc_offset;
    logic [TI_CHANNELS-1:0] dbg_sar1_active;
    logic [TI_CHANNELS-1:0] dbg_sar2_active;
    logic [TI_CHANNELS-1:0] dbg_sar1_done;
    logic [TI_CHANNELS-1:0] dbg_sar2_done;

    logic [STAGE1_BITS-1:0] sar1_code_unpk [TI_CHANNELS];
    logic [STAGE2_BITS-1:0] sar2_code_unpk [TI_CHANNELS];

    real vin_sampled [TI_CHANNELS];
    real vin_effective [TI_CHANNELS];
    real ch_offset [TI_CHANNELS];
    real residue [TI_CHANNELS];
    real res_amp [TI_CHANNELS];
    real res_comp [TI_CHANNELS];
    int unsigned sample_count [TI_CHANNELS];

    int unsigned total_samples;
    int unsigned cal_samples;
    int signed raw_err_sum;
    int signed cal_err_sum;

    real gain_ideal;
    real gain_error;
    real gain;
    real rda_lsb;
    real ramp_step;

    ti_pipelined_sar_adc #(
        .TI_CHANNELS(TI_CHANNELS),
        .STAGE1_BITS(STAGE1_BITS),
        .STAGE2_BITS(STAGE2_BITS),
        .REDUNDANCY_BITS(REDUNDANCY_BITS),
        .RDA_BITS(RDA_BITS),
        .OUT_BITS(OUT_BITS),
        .CH_W(CH_W)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .cmp1(cmp1),
        .cmp2(cmp2),
        .rda_cmp(rda_cmp),
        .adc_raw(adc_raw),
        .adc_out(adc_out),
        .adc_valid(adc_valid),
        .adc_ch(adc_ch),
        .ch_busy(),
        .dbg_sample(dbg_sample),
        .dbg_done(dbg_done),
        .dbg_sar1_code(dbg_sar1_code),
        .dbg_sar2_code(dbg_sar2_code),
        .dbg_sar1_dac(dbg_sar1_dac),
        .dbg_sar2_dac(dbg_sar2_dac),
        .dbg_rda_code(dbg_rda_code),
        .dbg_rda_step(dbg_rda_step),
        .dbg_dc_offset(dbg_dc_offset),
        .dbg_sar1_active(dbg_sar1_active),
        .dbg_sar2_active(dbg_sar2_active),
        .dbg_sar1_done(dbg_sar1_done),
        .dbg_sar2_done(dbg_sar2_done)
    );

    genvar gi;
    generate
        for (gi = 0; gi < TI_CHANNELS; gi = gi + 1) begin : gen_unpk
            assign sar1_code_unpk[gi] = dbg_sar1_code[gi];
            assign sar2_code_unpk[gi] = dbg_sar2_code[gi];
        end
    endgenerate

    function real dac1_from_code(input logic [STAGE1_BITS-1:0] code_in);
        int unsigned code_i;
        begin
            code_i = code_in;
            dac1_from_code = (code_i / (1.0 * (1 << STAGE1_BITS))) - 0.5;
        end
    endfunction

    function real dac2_from_code(input logic [STAGE2_BITS-1:0] code_in);
        int unsigned code_i;
        begin
            code_i = code_in;
            dac2_from_code = (code_i / (1.0 * (1 << STAGE2_BITS))) - 0.5;
        end
    endfunction

    function real rda_correction(input logic [RDA_BITS-1:0] code_in);
        int signed code_i;
        int signed center_i;
        begin
            code_i = code_in;
            center_i = 1 << (RDA_BITS - 1);
            rda_correction = (code_i - center_i) * rda_lsb;
        end
    endfunction

    function int unsigned ideal_code_from_vin(input real vin_in);
        real scaled;
        begin
            scaled = (vin_in + 0.5) * (1 << OUT_BITS);
            if (scaled < 0.0) begin
                ideal_code_from_vin = 0;
            end else if (scaled > ((1 << OUT_BITS) - 1)) begin
                ideal_code_from_vin = (1 << OUT_BITS) - 1;
            end else begin
                ideal_code_from_vin = int'(scaled);
            end
        end
    endfunction

    function int abs_int(input int val);
        begin
            if (val < 0) begin
                abs_int = -val;
            end else begin
                abs_int = val;
            end
        end
    endfunction

    always_comb begin
        cmp1 = '0;
        cmp2 = '0;
        rda_cmp = '0;
        for (int unsigned i = 0; i < TI_CHANNELS; i = i + 1) begin
            if (dbg_sar1_active[i]) begin
                cmp1[i] = (vin_effective[i] >= dac1_from_code(dbg_sar1_dac[i]));
            end
            if (dbg_sar2_active[i]) begin
                cmp2[i] = (res_comp[i] >= dac2_from_code(dbg_sar2_dac[i]));
            end
            if (dbg_rda_step[i] == 2'd1) begin
                rda_cmp[i] = (res_amp[i] >= 0.0);
            end else if (dbg_rda_step[i] == 2'd3) begin
                rda_cmp[i] = (res_comp[i] >= 0.0);
            end
        end
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int unsigned i = 0; i < TI_CHANNELS; i = i + 1) begin
                vin_sampled[i] <= 0.0;
                vin_effective[i] <= 0.0;
                residue[i] <= 0.0;
                res_amp[i] <= 0.0;
                res_comp[i] <= 0.0;
                sample_count[i] <= 0;
            end
            total_samples <= 0;
            cal_samples <= 0;
            raw_err_sum <= 0;
            cal_err_sum <= 0;
        end else begin
            for (int unsigned i = 0; i < TI_CHANNELS; i = i + 1) begin
                if (dbg_sample[i]) begin
                    real vin_calc;
                    vin_calc = -0.49 + (sample_count[i] * ramp_step);
                    if (vin_calc > 0.49) begin
                        vin_calc = -0.49;
                        sample_count[i] <= 0;
                    end else begin
                        sample_count[i] <= sample_count[i] + 1;
                    end
                    vin_sampled[i] <= vin_calc;
                    vin_effective[i] <= vin_calc + ch_offset[i];
                end
                if (dbg_sar1_done[i]) begin
                    residue[i] <= vin_effective[i] - dac1_from_code(dbg_sar1_code[i]);
                    res_amp[i] <= (vin_effective[i] - dac1_from_code(dbg_sar1_code[i])) * gain;
                end
                if (dbg_rda_step[i] == 2'd2) begin
                    res_comp[i] <= res_amp[i] + rda_correction(dbg_rda_code[i]);
                end
            end
        end
    end

    always_ff @(posedge clk) begin
        if (adc_valid) begin
            int unsigned ch_index;
            logic [OUT_BITS-1:0] expected;
            int unsigned ideal_code;
            int signed raw_err;
            int signed cal_err;
            ch_index = adc_ch;
            expected = {sar1_code_unpk[ch_index], sar2_code_unpk[ch_index][STAGE2_BITS-REDUNDANCY_BITS-1:0]};
            if (adc_raw !== expected) begin
                $display("ADC raw mismatch ch=%0d raw=%0d exp=%0d", ch_index, adc_raw, expected);
                $fatal;
            end

            ideal_code = ideal_code_from_vin(vin_sampled[ch_index]);
            raw_err = int'(adc_raw) - int'(ideal_code);
            cal_err = int'(adc_out) - int'(ideal_code);

            if (total_samples > 200) begin
                raw_err_sum <= raw_err_sum + abs_int(raw_err);
                cal_err_sum <= cal_err_sum + abs_int(cal_err);
                cal_samples <= cal_samples + 1;
            end
            total_samples <= total_samples + 1;
        end
    end

    initial begin
        clk = 1'b0;
        forever #2.5 clk = ~clk;
    end

    initial begin
        gain_ideal = 32.0;
        gain_error = 0.01;
        gain = gain_ideal * (1.0 + gain_error);
        rda_lsb = 0.002;
        ramp_step = 0.98 / 128.0;

        ch_offset[0] = 0.004;
        if (TI_CHANNELS > 1) begin
            ch_offset[1] = -0.003;
        end
        if (TI_CHANNELS > 2) begin
            for (int unsigned i = 2; i < TI_CHANNELS; i = i + 1) begin
                ch_offset[i] = 0.0;
            end
        end

        rst_n = 1'b0;
        repeat (10) @(posedge clk);
        rst_n = 1'b1;

        repeat (3000) @(posedge clk);

        for (int unsigned i = 0; i < TI_CHANNELS; i = i + 1) begin
            if (dbg_rda_code[i] == 8'h00 || dbg_rda_code[i] == 8'hFF) begin
                $display("RDA code saturated ch=%0d code=0x%0h", i, dbg_rda_code[i]);
                $fatal;
            end
        end

        if (cal_samples > 0) begin
            real raw_avg;
            real cal_avg;
            raw_avg = raw_err_sum / real'(cal_samples);
            cal_avg = cal_err_sum / real'(cal_samples);
            $display("DCOC avg abs error raw=%f corrected=%f samples=%0d", raw_avg, cal_avg, cal_samples);
            if (cal_err_sum >= raw_err_sum) begin
                $display("DCOC did not improve average error");
                $fatal;
            end
        end

        for (int unsigned i = 0; i < TI_CHANNELS; i = i + 1) begin
            $display("DCOC offset estimate ch=%0d = 0x%0h", i, dbg_dc_offset[i]);
        end

        $display("tb_ti_pipelined_sar_adc passed");
        $finish;
    end
endmodule
