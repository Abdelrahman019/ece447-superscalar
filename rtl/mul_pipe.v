// ---------------------------------------------------------------------------
// mul_pipe.v : 32x32 -> low 32 multiplier, 3-cycle latency, fully pipelined.
// Operands are applied in cycle 1; y is valid during cycle 3.
// ---------------------------------------------------------------------------
module mul_pipe (
    input  wire        clk,
    input  wire [31:0] a, b,
    output reg  [31:0] y
);
    reg [31:0] pll, plh, phl;       // partial products
    always @(posedge clk) begin
        pll <= a[15:0]  * b[15:0];
        plh <= {16'b0, a[15:0]}  * {16'b0, b[31:16]};
        phl <= {16'b0, a[31:16]} * {16'b0, b[15:0]};
        y   <= pll + ((plh + phl) << 16);
    end
endmodule
