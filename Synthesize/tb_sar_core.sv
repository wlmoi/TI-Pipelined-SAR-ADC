`timescale 1ns/1ps
module tb_sar_core;
    localparam int unsigned BITS = 7;

    logic clk;
    logic rst_n;
    logic start;
    logic cmp;
    logic busy;
    logic done;
    logic [BITS-1:0] code;
    logic [BITS-1:0] dac_code;
    logic phase_set;
    logic phase_eval;

    logic [BITS-1:0] target_code;

    sar_core #(
        .BITS(BITS)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .cmp(cmp),
        .busy(busy),
        .done(done),
        .code(code),
        .dac_code(dac_code),
        .phase_set(phase_set),
        .phase_eval(phase_eval)
    );

    assign cmp = (target_code >= dac_code);

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    task automatic run_case(input logic [BITS-1:0] target_in);
        begin
            target_code = target_in;
            start = 1'b1;
            @(posedge clk);
            start = 1'b0;
            wait (done);
            if (code !== target_in) begin
                $display("FAIL target=%0d code=%0d", target_in, code);
                $fatal;
            end
        end
    endtask

    initial begin
        rst_n = 1'b0;
        start = 1'b0;
        target_code = '0;
        repeat (4) @(posedge clk);
        rst_n = 1'b1;
        repeat (2) @(posedge clk);

        run_case(7'd3);
        run_case(7'd51);
        run_case(7'd64);
        run_case(7'd92);
        run_case(7'd125);

        $display("tb_sar_core passed");
        $finish;
    end
endmodule
