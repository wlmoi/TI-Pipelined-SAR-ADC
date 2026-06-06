# Pin List (ti_pipelined_sar_adc)

Bidirectional pins: none.

| Pin | Direction | Width | Notes |
| --- | --- | --- | --- |
| clk | Input | 1 | System clock |
| rst_n | Input | 1 | Active-low reset |
| cmp1 | Input | TI_CHANNELS | Stage 1 comparator outputs |
| cmp2 | Input | TI_CHANNELS | Stage 2 comparator outputs |
| rda_cmp | Input | TI_CHANNELS | RDA polarity comparator |
| adc_raw | Output | OUT_BITS | Raw ADC code (pre-calibration) |
| adc_out | Output | OUT_BITS | Calibrated ADC code |
| adc_valid | Output | 1 | Output valid strobe |
| adc_ch | Output | CH_W | Channel index |
| ch_busy | Output | TI_CHANNELS | Channel busy flags |
| dbg_sample | Output | TI_CHANNELS | Sample pulse per channel |
| dbg_done | Output | TI_CHANNELS | Channel done pulse |
| dbg_sar1_code | Output | TI_CHANNELS x STAGE1_BITS | Stage 1 SAR code |
| dbg_sar2_code | Output | TI_CHANNELS x STAGE2_BITS | Stage 2 SAR code |
| dbg_sar1_dac | Output | TI_CHANNELS x STAGE1_BITS | Stage 1 DAC drive code |
| dbg_sar2_dac | Output | TI_CHANNELS x STAGE2_BITS | Stage 2 DAC drive code |
| dbg_rda_code | Output | TI_CHANNELS x RDA_BITS | RDA SCC code |
| dbg_rda_step | Output | TI_CHANNELS x 2 | RDA step state |
| dbg_dc_offset | Output | TI_CHANNELS x CAL_W | Digital offset estimate |
| dbg_sar1_active | Output | TI_CHANNELS | Stage 1 active flag |
| dbg_sar2_active | Output | TI_CHANNELS | Stage 2 active flag |
| dbg_sar1_done | Output | TI_CHANNELS | Stage 1 done flag |
| dbg_sar2_done | Output | TI_CHANNELS | Stage 2 done flag |

Notes:
- dbg_* pins are optional for top-level synthesis; they can be removed or tied off in integration.
