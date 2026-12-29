// ---------------------------------------------------------------------------
// fpu.v : IEEE-754 single-precision add / multiply, 4-cycle latency, pipelined.
//   Round to nearest even. Simplifications: subnormal inputs and results are
//   flushed to signed zero; every NaN result is the canonical 7FC00000; no
//   exception flags. Operands applied in cycle 1; y is valid during cycle 4.
// ---------------------------------------------------------------------------
module fpu (
    input  wire        clk,
    input  wire        is_mul,
    input  wire [31:0] a, b,
    output reg  [31:0] y
);
    localparam QNAN = 32'h7FC0_0000;
    // ---- stage 1: unpack, special cases, align / partial products ----------
    wire sa = a[31], sb = b[31];
    wire [7:0] ea = a[30:23], eb = b[30:23];
    wire za = (ea == 0), zb = (eb == 0);
    wire ia = (ea == 8'hFF) && (a[22:0] == 0), ib = (eb == 8'hFF) && (b[22:0] == 0);
    wire na = (ea == 8'hFF) && (a[22:0] != 0), nb = (eb == 8'hFF) && (b[22:0] != 0);
    wire [23:0] ma = za ? 24'd0 : {1'b1, a[22:0]};
    wire [23:0] mb = zb ? 24'd0 : {1'b1, b[22:0]};

    wire swap = {eb, mb} > {ea, ma};
    wire        sl = swap ? sb : sa,  ss = swap ? sa : sb;
    wire [7:0]  el = swap ? eb : ea,  es = swap ? ea : eb;
    wire [23:0] ml = swap ? mb : ma,  ms = swap ? ma : mb;
    wire [7:0]  d  = el - es;
    wire [53:0] shifted = {ms, 30'b0} >> d;
    wire [26:0] ms_al = (d > 8'd27) ? {26'b0, |ms} : {shifted[53:28], |shifted[27:0]};

    reg        s1_mul, s1_spec, s1_sign, s1_sub, s1_zsign;
    reg [31:0] s1_sv;
    reg signed [10:0] s1_e;
    reg [26:0] s1_x, s1_y;
    reg [47:0] s1_p;
    always @(posedge clk) begin
        s1_mul  <= is_mul;
        s1_p    <= ma * mb;
        s1_x    <= {ml, 3'b0};
        s1_y    <= ms_al;
        s1_sub  <= sl ^ ss;
        s1_sign <= is_mul ? (sa ^ sb) : sl;
        s1_zsign<= is_mul ? (sa ^ sb) : (sa & sb);          // sign of an exact zero
        s1_e    <= is_mul ? ($signed({3'b0, ea}) + $signed({3'b0, eb}) - 11'sd127)
                          : $signed({3'b0, el});
        s1_spec <= na | nb | ia | ib;
        if (na | nb)                               s1_sv <= QNAN;
        else if (is_mul && ((ia & zb) | (ib & za)))s1_sv <= QNAN;
        else if (is_mul)                           s1_sv <= {sa ^ sb, 8'hFF, 23'b0};
        else if (ia & ib & (sa ^ sb))              s1_sv <= QNAN;
        else                                       s1_sv <= {ia ? sa : sb, 8'hFF, 23'b0};
    end
    // ---- stage 2: add / subtract, or compress the product ------------------
    reg        s2_spec, s2_sign, s2_zsign;
    reg [31:0] s2_sv;
    reg signed [10:0] s2_e;
    reg [27:0] s2_m;                    // carry . 24-bit significand . G R S
    always @(posedge clk) begin
        s2_spec <= s1_spec; s2_sv <= s1_sv; s2_sign <= s1_sign; s2_zsign <= s1_zsign;
        s2_e    <= s1_e;
        s2_m    <= s1_mul ? {s1_p[47:21], |s1_p[20:0]} & 28'hFFFFFFF
                          : (s1_sub ? {1'b0, s1_x} - {1'b0, s1_y} : {1'b0, s1_x} + {1'b0, s1_y});
    end
    // ---- stage 3: normalise -------------------------------------------------
    reg [4:0] lz; integer k;
    always @* begin
        lz = 5'd27;
        for (k = 0; k <= 26; k = k + 1) if (s2_m[k]) lz = 26 - k;
    end
    reg        s3_spec, s3_sign, s3_zero;
    reg [31:0] s3_sv;
    reg signed [10:0] s3_e;
    reg [26:0] s3_m;
    always @(posedge clk) begin
        s3_spec <= s2_spec; s3_sv <= s2_sv;
        s3_zero <= (s2_m == 0);
        s3_sign <= (s2_m == 0) ? s2_zsign : s2_sign;
        if (s2_m[27]) begin s3_m <= {s2_m[27:2], |s2_m[1:0]}; s3_e <= s2_e + 11'sd1; end
        else begin          s3_m <= s2_m[26:0] << lz;         s3_e <= s2_e - $signed({6'b0, lz}); end
    end
    // ---- stage 4: round and pack (combinational, on the result bus) --------
    wire rnd = s3_m[2] & (s3_m[1] | s3_m[0] | s3_m[3]);
    wire [24:0] r = {1'b0, s3_m[26:3]} + {24'b0, rnd};
    wire signed [10:0] re = s3_e + (r[24] ? 11'sd1 : 11'sd0);
    wire [22:0] rf = r[24] ? r[23:1] : r[22:0];
    always @* begin
        if (s3_spec)                    y = s3_sv;
        else if (s3_zero || re <= 0)    y = {s3_sign, 31'b0};
        else if (re >= 11'sd255)        y = {s3_sign, 8'hFF, 23'b0};
        else                            y = {s3_sign, re[7:0], rf};
    end
endmodule
