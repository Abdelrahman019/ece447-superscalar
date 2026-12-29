// ---------------------------------------------------------------------------
// tb_cpu.v : self-checking testbench for every policy
//   Loads a program, runs to HALT, then compares all 48 architectural registers,
//   the data memory and the committed-instruction count with the values produced
//   by the Python golden model. Performance counters live here, driven by the
//   ev_* event outputs of the core.
//   Plusargs: +prog=<prefix> (reads <prefix>.imem .dmem .regs .mem .meta)
//             +trace=<file>  +vcd=<file>
// ---------------------------------------------------------------------------
`timescale 1ns/1ps
module tb_cpu;
    parameter POLICY = 3, N_ALU = 2, WIN = 16, BTFN = 1, RENAME_EN = 1, RW = 5, NPHYS = 80;
    localparam MEMW = 4096, MAXCYC = 400000;

    reg clk = 0, rst = 1;
    always #5 clk = ~clk;
    reg  [5:0] dbg_idx = 0;  wire [31:0] dbg_val;
    wire halted, ev_branch, ev_mispred;
    wire [1:0] ev_issue, ev_commit;  wire [2:0] ev_cause0, ev_cause1, ev_dep;  wire [5:0] ev_fu;

    superscalar_top #(.POLICY(POLICY), .N_ALU(N_ALU), .WIN(WIN), .BTFN(BTFN), .RENAME_EN(RENAME_EN),
                      .RW(RW), .NPHYS(NPHYS)) dut (
        .clk(clk), .rst(rst), .halted(halted), .dbg_idx(dbg_idx), .dbg_val(dbg_val),
        .ev_issue(ev_issue), .ev_commit(ev_commit), .ev_cause0(ev_cause0), .ev_cause1(ev_cause1),
        .ev_fu(ev_fu), .ev_branch(ev_branch), .ev_mispred(ev_mispred), .ev_dep(ev_dep));

    reg [31:0] xregs [0:47], xmem [0:MEMW-1], meta [0:0];
    reg [8*200-1:0] prog, fn;
    integer i, errors, tfile;
    // ---- performance counters ------------------------------------------------------
    integer cycles, committed, issued, branches, mispred;
    integer z [0:7], h [0:7];           // zero-issue cycles / lost second slots, by cause
    integer fu [0:5], dep [0:2], two;
    initial begin
        cycles = 0; committed = 0; issued = 0; branches = 0; mispred = 0; two = 0;
        for (i = 0; i < 8; i = i + 1) begin z[i] = 0; h[i] = 0; end
        for (i = 0; i < 6; i = i + 1) fu[i] = 0;
        for (i = 0; i < 3; i = i + 1) dep[i] = 0;
    end
    integer n;
    always @(posedge clk) if (!rst && !halted) begin
        cycles    = cycles + 1;
        committed = committed + ev_commit;
        issued    = issued + ev_issue;
        branches  = branches + ev_branch;
        mispred   = mispred + ev_mispred;
        if (ev_issue == 2) two = two + 1;
        if (ev_issue == 0) z[ev_cause0] = z[ev_cause0] + 1;
        if (ev_issue == 1) h[ev_cause1] = h[ev_cause1] + 1;
        for (n = 0; n < 6; n = n + 1) fu[n] = fu[n] + ev_fu[n];
        for (n = 0; n < 3; n = n + 1) dep[n] = dep[n] + ev_dep[n];
    end

    initial begin
        if (!$value$plusargs("prog=%s", prog)) begin $display("FAIL no +prog"); $finish; end
        for (i = 0; i < MEMW; i = i + 1) begin
            dut.u_imem.mem[i] = 32'h00000013; dut.u_dmem.mem[i] = 0; xmem[i] = 0;
        end
        $sformat(fn, "%0s.imem", prog); $readmemh(fn, dut.u_imem.mem);
        $sformat(fn, "%0s.dmem", prog); $readmemh(fn, dut.u_dmem.mem);
        $sformat(fn, "%0s.regs", prog); $readmemh(fn, xregs);
        $sformat(fn, "%0s.mem",  prog); $readmemh(fn, xmem);
        $sformat(fn, "%0s.meta", prog); $readmemh(fn, meta);
        if ($value$plusargs("vcd=%s", fn)) begin $dumpfile(fn); $dumpvars(0, tb_cpu); end
        #1;
        if ($value$plusargs("trace=%s", fn)) begin
            tfile = $fopen(fn, "w");
            set_trace;
        end
        repeat (3) @(posedge clk);
        #1 rst = 0;
        while (!halted && cycles < MAXCYC) @(posedge clk) #1;
        repeat (10) @(posedge clk);                     // let write-back drain
        // ---- check against the golden model ------------------------------------------
        errors = 0;
        if (!halted) begin $display("  timeout"); errors = errors + 1; end
        for (i = 0; i < 48; i = i + 1) begin
            dbg_idx = i; #1;
            if (dbg_val !== xregs[i]) begin
                errors = errors + 1;
                $display("  reg %0s%0d = %h, expected %h", i < 32 ? "x" : "f", i % 32, dbg_val, xregs[i]);
            end
        end
        for (i = 0; i < MEMW; i = i + 1)
            if (dut.u_dmem.mem[i] !== xmem[i]) begin
                errors = errors + 1;
                if (errors < 20) $display("  mem[%h] = %h, expected %h", i*4, dut.u_dmem.mem[i], xmem[i]);
            end
        if (committed != meta[0]) begin
            errors = errors + 1; $display("  committed %0d, expected %0d", committed, meta[0]);
        end
        $display("PERF cycles=%0d committed=%0d issued=%0d two=%0d branches=%0d mispred=%0d z_raw=%0d z_false=%0d z_res=%0d z_order=%0d z_branch=%0d z_empty=%0d h_raw=%0d h_false=%0d h_res=%0d h_order=%0d h_branch=%0d h_empty=%0d alu0=%0d alu1=%0d fp=%0d mem=%0d d_raw=%0d d_war=%0d d_waw=%0d",
            cycles, committed, issued, two, branches, mispred, z[1], z[2], z[3], z[4], z[5], z[6],
            h[1], h[2], h[3], h[4], h[5], h[6], fu[0], fu[1], fu[4], fu[5], dep[0], dep[1], dep[2]);
        $display("%s errors=%0d", errors == 0 ? "PASS" : "FAIL", errors);
        $finish;
    end

    generate
        if (POLICY == 1 || POLICY == 2) begin : t
            task go; dut.g_inorder.core.tf = tfile; endtask
        end else if (POLICY == 3) begin : t
            task go; dut.g_ooo.core.tf = tfile; endtask
            // functional coverage: how often each corner of the machine was reached
            integer c_rob = 0, c_win = 0, c_preg = 0, c_sq = 0, c_ck = 0, c_fwd = 0, c_ord = 0, c_sqsh = 0, c_two = 0;
            always @(posedge clk) if (!rst && !halted) begin
                if (dut.g_ooo.core.v0 && !dut.g_ooo.core.stop) begin
                    c_rob  = c_rob  + (dut.g_ooo.core.rcount >= (1 << RW));
                    c_win  = c_win  + !dut.g_ooo.core.fw0;
                    c_preg = c_preg + (dut.g_ooo.core.u0[36] && !dut.g_ooo.core.fp0);
                    c_sq   = c_sq   + (dut.g_ooo.core.st0 && !dut.g_ooo.core.sq_ok0);
                    c_ck   = c_ck   + (dut.g_ooo.core.b0 && !dut.g_ooo.core.fck);
                end
                c_fwd  = c_fwd  + (dut.g_ooo.core.l2_v && dut.g_ooo.core.l2_w && dut.g_ooo.core.hit);
                c_ord  = c_ord  + |(dut.g_ooo.core.w_v & dut.g_ooo.core.w_ord);
                c_sqsh = c_sqsh + ev_mispred;
                c_two  = c_two  + (ev_commit == 2);
            end
            always @(posedge halted) if ($test$plusargs("cover"))
                $display("COVER rob_full=%0d window_full=%0d no_free_preg=%0d sq_full=%0d no_checkpoint=%0d store_fwd=%0d load_waits_store=%0d squash=%0d commit2=%0d",
                         c_rob, c_win, c_preg, c_sq, c_ck, c_fwd, c_ord, c_sqsh, c_two);
        end else begin : t
            task go; ; endtask
        end
    endgenerate
    task set_trace; t.go; endtask
endmodule
