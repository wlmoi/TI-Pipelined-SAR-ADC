# Programmable SAR ADC (Digital Control RTL)

This folder contains synthesizable SystemVerilog for a programmable, two-stage pipelined SAR ADC controller with a background RDA loop and a digital background offset calibration (DCOC) block, plus curated testbenches that model the analog behavior in a simplified way.

Key features
- Parameterized resolution (stage bits and redundancy)
- Two-way time-interleaved scheduling (TI_CHANNELS parameter)
- Background RDA loop with 8-bit SCC control code
- Digital background offset calibration for TI robustness
- Synthesizable RTL (no real or integer types in RTL)

Files
- sar_core.sv: SAR bit-cycle controller
- rda_controller.sv: RDA update loop
- sar_channel.sv: two-stage pipelined SAR channel
- ti_pipelined_sar_adc.sv: top-level TI wrapper with DCOC
- tb_sar_core.sv: SAR core unit test
- tb_ti_pipelined_sar_adc.sv: system test with simplified analog model and DCOC checks
- pins.md: pin list and directions

How to run (Icarus Verilog)
- Linux or Colab:
  - sudo apt-get update -y
  - sudo apt-get install -y iverilog
  - iverilog -g2012 -s tb_sar_core -o out_sar_core.vvp sar_core.sv tb_sar_core.sv
  - vvp out_sar_core.vvp
  - iverilog -g2012 -s tb_ti_pipelined_sar_adc -o out_ti.vvp sar_core.sv rda_controller.sv sar_channel.sv ti_pipelined_sar_adc.sv tb_ti_pipelined_sar_adc.sv
  - vvp out_ti.vvp
- Windows PowerShell:
  - iverilog -g2012 -s tb_sar_core -o out_sar_core.vvp sar_core.sv tb_sar_core.sv
  - vvp out_sar_core.vvp
  - iverilog -g2012 -s tb_ti_pipelined_sar_adc -o out_ti.vvp sar_core.sv rda_controller.sv sar_channel.sv ti_pipelined_sar_adc.sv tb_ti_pipelined_sar_adc.sv
  - vvp out_ti.vvp

Notes
- Analog blocks are abstracted in the testbenches; replace with AMS models for mixed-signal verification.
- Digital combine logic is simplified and intended as a reusable template for further calibration work.
- Architecture inspiration is noted in the top-level RTL comments.

Reference:
[https://ieeexplore.ieee.org/document/11482589](https://ieeexplore.ieee.org/document/11482589)