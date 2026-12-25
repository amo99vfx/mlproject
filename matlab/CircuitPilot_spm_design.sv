// =====================================================================
//  spm  -  Serial-Parallel Multiplier (unsigned), CircuitPilot AI
//  Same idea as the OpenLane "spm" example design:
//    x : N-bit operand loaded in parallel
//    y : second operand fed in serially, LSB first, 1 bit per clock
//    p : product comes out serially, LSB first, 1 bit per clock
//  Hardware: N cells, each = AND gate + full adder + 2 flip-flops
//  (carry-save shift-add). Only N cells for an N x N multiply, which is
//  why spm is tiny in area.
// =====================================================================
module spm #(parameter N = 32) (
    input  wire         clk,
    input  wire         rst,      // synchronous, active high
    input  wire [N-1:0] x,        // parallel operand
    input  wire         y,        // serial operand bit
    output wire         p         // serial product bit
);
    reg  [N-1:0] s, c;            // sum and carry flip-flops of each cell
    wire [N-1:0] pp = x & {N{y}}; // partial product bits (AND gates)
    wire [N:0]   sin = {1'b0, s}; // sum entering each cell from its left neighbour
    integer i;
    always @(posedge clk) begin
        if (rst) begin
            s <= {N{1'b0}};
            c <= {N{1'b0}};
        end else begin
            for (i = 0; i < N; i = i + 1)
                {c[i], s[i]} <= pp[i] + sin[i+1] + c[i];   // full adder per cell
        end
    end
    assign p = s[0];
endmodule

// =====================================================================
//  spm_top  -  wrapper: load a and b, pulse start, get the 2N-bit
//  product after 2N+1 clocks (done = 1 for one cycle).
// =====================================================================
module spm_top #(parameter N = 32) (
    input  wire           clk,
    input  wire           rst,
    input  wire           start,
    input  wire [N-1:0]   a,
    input  wire [N-1:0]   b,
    output reg  [2*N-1:0] product,
    output reg            busy,
    output reg            done
);
    reg  [N-1:0]   xa;            // parallel operand register
    reg  [2*N-1:0] yb;            // serial operand, zero-padded to 2N bits
    reg  [7:0]     cnt;
    reg            core_rst;
    wire           pbit;

    spm #(.N(N)) core (.clk(clk), .rst(core_rst), .x(xa), .y(yb[0]), .p(pbit));

    always @(posedge clk) begin
        done <= 1'b0;
        if (rst) begin
            busy <= 1'b0; cnt <= 0; core_rst <= 1'b1; product <= 0; xa <= 0; yb <= 0;
        end else if (start && !busy) begin
            xa <= a;  yb <= {{N{1'b0}}, b};
            cnt <= 0; busy <= 1'b1; core_rst <= 1'b0;
        end else if (busy) begin
            yb <= yb >> 1;
            cnt <= cnt + 1'b1;
            if (cnt != 0)                       // core output lags its input by one clock
                product <= {pbit, product[2*N-1:1]};
            if (cnt == 2*N) begin
                busy <= 1'b0; done <= 1'b1; core_rst <= 1'b1;
            end
        end
    end
endmodule
