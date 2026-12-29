// ---------------------------------------------------------------------------
// tb_fpu.v : streams operand pairs through the FPU, one per cycle, and compares
//   each result with the golden value. +vec=<file>, lines: op a b expected (hex)
// ---------------------------------------------------------------------------
`timescale 1ns/1ps
module tb_fpu;
    reg clk = 0; always #5 clk = ~clk;
    reg op; reg [31:0] a, b; wire [31:0] y;
    fpu dut (.clk(clk), .is_mul(op), .a(a), .b(b), .y(y));
    reg [127:0] v [0:200000];
    reg [8*200-1:0] fn; integer i, n, errors;
    initial begin
        if (!$value$plusargs("vec=%s", fn)) $finish;
        if (!$value$plusargs("n=%d", n)) n = 0;
        $readmemh(fn, v);
        errors = 0;
        for (i = 0; i < n + 3; i = i + 1) begin
            if (i < n) begin op = v[i][96]; a = v[i][95:64]; b = v[i][63:32]; end
            #1;
            if (i >= 3 && y !== v[i-3][31:0]) begin
                errors = errors + 1;
                if (errors < 10) $display("  op%0d %h %h -> %h, expected %h", v[i-3][96], v[i-3][95:64], v[i-3][63:32], y, v[i-3][31:0]);
            end
            @(posedge clk); #1;
        end
        $display("%s fpu vectors=%0d errors=%0d", errors == 0 ? "PASS" : "FAIL", n, errors);
        $finish;
    end
endmodule
