// =====================================================================
//  CircuitPilot AI  ->  EDA Playground testbench (auto-generated)
//  Generated : {{GEN}}
//  Run on EDA Playground: Tools & Simulators = Icarus Verilog 12,
//  tick "Open EPWave after run", paste design.sv on the right and
//  this file on the left, press Run.
// ---------------------------------------------------------------------
//  ML PREDICTION FOR THIS CONFIGURATION  ({{SOURCE}})
//    design            : {{DESIGN}}
//    clock period      : {{CLK_NS}} ns  ({{FREQ}} MHz)
//    core utilisation  : {{UTIL}} %
//    placement density : {{DENS}}
//    synth strategy    : {{STRAT}}
//    predicted outcome : {{VERDICT}}   P(PASS) {{P_PASS}} %
//    predicted area    : {{AREA}} um^2
//    predicted power   : {{POWER}} mW
//    predicted WNS     : {{WNS}} ns
// ---------------------------------------------------------------------
//  What this simulation proves: the multiplier is FUNCTIONALLY correct
//  when clocked at the predicted frequency. RTL simulation has no gate
//  delays, so timing (WNS) is checked by OpenROAD, not here.
// =====================================================================
`timescale 1ns/1ps
module tb;
    localparam integer N       = 32;
    localparam real    CLK_NS  = {{CLK_NS}};
    localparam integer ML_PASS = {{ML_PASS}};     // 1 = model predicts PASS
    localparam real    ML_WNS  = {{WNS}};

    reg            clk = 1'b0, rst = 1'b1, start = 1'b0;
    reg  [N-1:0]   a = 0, b = 0;
    wire [2*N-1:0] product;
    wire           busy, done;

    spm_top #(.N(N)) dut (.clk(clk), .rst(rst), .start(start), .a(a), .b(b),
                          .product(product), .busy(busy), .done(done));

    always #(CLK_NS/2.0) clk = ~clk;              // clock at the ML-chosen period

    integer pass_cnt = 0, fail_cnt = 0, total = 0, k;
    integer tc_pass, tc_fail;
    reg [2*N-1:0] expected;
    real t0, t1, lat_ns, thr;

    task automatic multiply(input [N-1:0] x, input [N-1:0] y, input integer show);
        begin
            @(posedge clk) begin a <= x; b <= y; start <= 1'b1; end
            @(posedge clk) start <= 1'b0;
            @(posedge done); #(CLK_NS/10.0);
            expected = {{N{1'b0}}, x} * {{N{1'b0}}, y};
            total = total + 1;
            if (product === expected) begin
                pass_cnt = pass_cnt + 1; tc_pass = tc_pass + 1;
                if (show) $display("  PASS  %10d x %10d = %20d", x, y, product);
            end else begin
                fail_cnt = fail_cnt + 1; tc_fail = tc_fail + 1;
                $display("  FAIL  %10d x %10d : got %0d, expected %0d", x, y, product, expected);
            end
        end
    endtask

    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb);

        $display("");
        $display("==============================================================");
        $display(" CircuitPilot AI  |  {{DESIGN}} @ %0.2f ns (%0.1f MHz)", CLK_NS, 1000.0/CLK_NS);
        $display(" ML prediction    : {{VERDICT}}, P(PASS) {{P_PASS}} %%, WNS {{WNS}} ns");
        $display("==============================================================");
        if (!ML_PASS || ML_WNS < 0.0)
            $display(" WARNING: the ML model predicts this clock FAILS on silicon.\n Functional simulation can still pass; physical design would not.");

        repeat (3) @(posedge clk);
        rst <= 1'b0;

        // ---------- TC1: directed corner cases ----------
        $display("\n[TC1] Directed corner cases");
        tc_pass = 0; tc_fail = 0;
        multiply(0, 0, 1);
        multiply(0, 32'hFFFF_FFFF, 1);
        multiply(1, 32'd123456789, 1);
        multiply(32'd987654321, 1, 1);
        multiply(32'hFFFF_FFFF, 32'hFFFF_FFFF, 1);
        multiply(32'h8000_0000, 2, 1);
        multiply(32'hAAAA_AAAA, 32'h5555_5555, 1);
        multiply(12345, 6789, 1);
        $display("  TC1: %0d passed, %0d failed", tc_pass, tc_fail);
        $dumpoff;                                 // keep the waveform small

        // ---------- TC2: random regression ----------
        $display("\n[TC2] 1000 random multiplications vs golden model");
        tc_pass = 0; tc_fail = 0;
        for (k = 0; k < 1000; k = k + 1) multiply($random, $random, 0);
        $display("  TC2: %0d passed, %0d failed", tc_pass, tc_fail);

        // ---------- TC3: latency & throughput at the ML clock ----------
        $display("\n[TC3] Latency and throughput at the predicted clock");
        tc_pass = 0; tc_fail = 0;
        t0 = $realtime;
        for (k = 0; k < 10; k = k + 1) multiply($random, $random, 0);
        t1 = $realtime;
        lat_ns = (t1 - t0) / 10.0;
        thr    = 1000.0 / lat_ns;
        $display("  %0d clock cycles per multiply -> %0.1f ns latency, %0.2f M multiplies/s",
                 $rtoi(lat_ns / CLK_NS + 0.5), lat_ns, thr);

        // ---------- report ----------
        $display("\n==============================================================");
        $display(" REPORT: ML prediction vs simulation");
        $display("--------------------------------------------------------------");
        $display(" From CircuitPilot (ML)  | outcome {{VERDICT}}, P(PASS) {{P_PASS}} %%");
        $display("                         | area {{AREA}} um^2, power {{POWER}} mW, WNS {{WNS}} ns");
        $display(" From this simulation    | %0d / %0d multiplications correct", pass_cnt, total);
        $display("                         | %0.2f M multiplies/s at %0.1f MHz", thr, 1000.0/CLK_NS);
        $display("--------------------------------------------------------------");
        if (fail_cnt == 0) $display(" FUNCTIONAL RESULT: ALL TESTS PASSED");
        else               $display(" FUNCTIONAL RESULT: %0d TESTS FAILED", fail_cnt);
        $display(" Next: run the exported OpenLane package to confirm area, power");
        $display(" and WNS on real silicon layout (OpenROAD).");
        $display("==============================================================\n");
        $finish;
    end
endmodule
