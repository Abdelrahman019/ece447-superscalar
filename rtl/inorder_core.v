// ---------------------------------------------------------------------------
// inorder_core.v : Milestone 2. Dual-issue, in-order issue.
//   POLICY_A = 1 : in-order completion      (policy A)
//   POLICY_A = 0 : out-of-order completion  (policy B)
//   Stages: F D I E W. Operands are read (or bypassed) in I. Every unit is fully
//   pipelined with a fixed latency, so a per-register down-counter is enough to
//   know when a pending result reaches the bypass network.
// ---------------------------------------------------------------------------
`include "defines.vh"
module inorder_core #(parameter POLICY_A = 0, parameter N_ALU = 2, parameter BTFN = 1) (
    input  wire        clk, rst,
    output wire [31:0] iaddr0, iaddr1,
    input  wire [31:0] idata0, idata1,
    output wire [31:0] draddr,
    input  wire [31:0] drdata,
    output wire        dwe,
    output wire [31:0] dwaddr, dwdata,
    output reg         halted,
    input  wire [5:0]  dbg_idx,
    output wire [31:0] dbg_val,
    output wire [1:0]  ev_issue, ev_commit,
    output reg  [2:0]  ev_cause0, ev_cause1,
    output wire [5:0]  ev_fu,
    output wire        ev_branch, ev_mispred,
    output wire [2:0]  ev_dep
);
    integer i, j;
    // ---- front end ----------------------------------------------------------------
    wire v0, v1, recovering;
    wire [`UW-1:0] u0, u1;
    wire [1:0] pop;
    wire mispredict;  wire [31:0] rpc;
    frontend #(.BTFN(BTFN)) fe (.clk(clk), .rst(rst), .iaddr0(iaddr0), .iaddr1(iaddr1),
        .idata0(idata0), .idata1(idata1), .redirect(mispredict), .redirect_pc(rpc),
        .pop(pop), .v0(v0), .v1(v1), .u0(u0), .u1(u1), .recovering(recovering));

    function [2:0] lat(input [2:0] fu);
        case (fu)
            `FU_MUL: lat = `LAT_MUL;
            `FU_FP:  lat = `LAT_FP;
            `FU_MEM: lat = `LAT_MEM;
            default: lat = `LAT_ALU;
        endcase
    endfunction
    function on_alu(input [2:0] fu);   on_alu   = (fu == `FU_ALU) | (fu == `FU_MUL); endfunction

    // ---- architectural state and scoreboard ------------------------------------------
    reg [31:0] rf  [0:47];
    reg [2:0]  cnt [0:47];     // cycles until the newest pending write is on a bypass bus
    reg [2:0]  rem;            // cycles until the last instruction in flight completes

    // ---- hazard checks for slot 0 -----------------------------------------------------
    wire [2:0] l0 = lat(u0[`U_FU]), l1 = lat(u1[`U_FU]);
    wire raw0  = (u0[`U_USE1] & cnt[u0[`U_RS1]] != 0) | (u0[`U_USE2] & cnt[u0[`U_RS2]] != 0);
    wire waw0  = u0[`U_WEN] & (l0 <= cnt[u0[`U_RD]]);
    wire ord0  = (POLICY_A != 0) & (l0 < rem);
    wire go_ok = ~mispredict & ~halted;
    wire halt0 = u0[`U_HALT];
    wire drained;
    wire issue0 = go_ok & v0 & ~halt0 & ~raw0 & ~waw0 & ~ord0;
    wire take_halt = go_ok & v0 & halt0 & drained;

    // ---- dependency check inside the issue group (slot 1 against slot 0) ----------------
    wire dep_raw = u0[`U_WEN] & ((u1[`U_USE1] & u1[`U_RS1] == u0[`U_RD]) |
                                 (u1[`U_USE2] & u1[`U_RS2] == u0[`U_RD]));
    wire dep_waw = u0[`U_WEN] & u1[`U_WEN] & (u0[`U_RD] == u1[`U_RD]);
    // WAR is detected but never blocks: both slots read registers in I, before any write in W.
    wire dep_war = u1[`U_WEN] & ((u0[`U_USE1] & u0[`U_RS1] == u1[`U_RD]) |
                                 (u0[`U_USE2] & u0[`U_RS2] == u1[`U_RD]));
    // ---- resource check inside the issue group ------------------------------------------
    wire a0_only0 = (u0[`U_FU] == `FU_MUL) | u0[`U_BR] | u0[`U_JALR];  // needs ALU0
    wire a0_only1 = (u1[`U_FU] == `FU_MUL) | u1[`U_BR] | u1[`U_JALR];
    wire res1 = (u0[`U_FU] == `FU_FP  & u1[`U_FU] == `FU_FP)  |
                (u0[`U_FU] == `FU_MEM & u1[`U_FU] == `FU_MEM) |
                (a0_only0 & a0_only1) |
                ((N_ALU < 2) & on_alu(u0[`U_FU]) & on_alu(u1[`U_FU]));
    wire raw1 = dep_raw | (u1[`U_USE1] & cnt[u1[`U_RS1]] != 0) | (u1[`U_USE2] & cnt[u1[`U_RS2]] != 0);
    wire waw1 = dep_waw | (u1[`U_WEN] & (l1 <= cnt[u1[`U_RD]]));
    wire ord1 = (POLICY_A != 0) & ((l1 < rem) | (l1 < l0));
    wire issue1 = issue0 & v1 & ~u1[`U_HALT] & ~raw1 & ~waw1 & ~res1 & ~ord1;
    assign pop = issue1 ? 2'd2 : issue0 ? 2'd1 : 2'd0;

    // ---- execution units ------------------------------------------------------------------
    // "sl" remembers the issue slot: a mispredicted branch in slot 0 kills its slot-1 partner.
    localparam NA = N_ALU;
    localparam NB = N_ALU + 3;                 // result buses: ALUs, MUL, MEM, FP
    localparam B_MUL = N_ALU, B_MEM = N_ALU + 1, B_FP = N_ALU + 2;

    reg            a_v [0:NA-1];  reg a_sl [0:NA-1];
    reg  [`UW-1:0] a_u [0:NA-1];  reg [31:0] a_a [0:NA-1], a_b [0:NA-1];
    reg            m1_v, m1_sl, m2_v, m3_v;    reg [`UW-1:0] m1_u, m2_u, m3_u;  reg [31:0] m1_a, m1_b;
    reg            l1_v, l1_sl, l2_v;          reg [`UW-1:0] l1_u, l2_u;        reg [31:0] l1_a, l1_b, l2_addr, l2_d;
    reg            f1_v, f1_sl, f2_v, f3_v, f4_v; reg [`UW-1:0] f1_u, f2_u, f3_u, f4_u; reg [31:0] f1_a, f1_b;
    reg            x_v0, x_v1;                 // instructions issued last cycle, for commit counting

    wire [31:0] a_y [0:NA-1];  wire a_mp [0:NA-1];  wire [31:0] a_rpc [0:NA-1];
    genvar g;
    generate for (g = 0; g < NA; g = g + 1) begin : g_alu
        alu u_alu (.uop(a_u[g]), .a(a_a[g]), .b(a_b[g]), .y(a_y[g]), .mispredict(a_mp[g]), .redirect_pc(a_rpc[g]));
    end endgenerate
    assign mispredict = a_v[0] & a_mp[0];      // only ALU0 executes BR / JALR
    assign rpc        = a_rpc[0];
    wire   kill1      = mispredict & ~a_sl[0]; // kills slot-1 instructions now in E stage 1

    wire [31:0] mul_y, fp_y;
    mul_pipe u_mul (.clk(clk), .a(m1_a), .b(m1_b), .y(mul_y));
    fpu      u_fpu (.clk(clk), .is_mul(f1_u[`U_FPMUL]), .a(f1_a), .b(f1_b), .y(fp_y));
    assign draddr = l2_addr;
    assign dwe    = l2_v & l2_u[`U_STORE];
    assign dwaddr = l2_addr;
    assign dwdata = l2_d;

    // ---- result buses and write-back registers ----------------------------------------------
    reg         bus_v [0:NB-1];  reg [5:0] bus_rd [0:NB-1];  reg [31:0] bus_y [0:NB-1];
    reg         wb_v  [0:NB-1];  reg [5:0] wb_rd  [0:NB-1];  reg [31:0] wb_y  [0:NB-1];
    always @* begin
        for (j = 0; j < NA; j = j + 1) begin
            bus_v[j]  = a_v[j] & a_u[j][`U_WEN] & ~(kill1 & a_sl[j]);
            bus_rd[j] = a_u[j][`U_RD];
            bus_y[j]  = a_y[j];
        end
        bus_v[B_MUL] = m3_v & m3_u[`U_WEN]; bus_rd[B_MUL] = m3_u[`U_RD]; bus_y[B_MUL] = mul_y;
        bus_v[B_MEM] = l2_v & l2_u[`U_WEN]; bus_rd[B_MEM] = l2_u[`U_RD]; bus_y[B_MEM] = drdata;
        bus_v[B_FP]  = f4_v & f4_u[`U_WEN]; bus_rd[B_FP]  = f4_u[`U_RD]; bus_y[B_FP]  = fp_y;
    end

    // ---- operand read with bypass (buses first, then W, then register file) -------------------
    reg [5:0] rs [0:3];  reg [31:0] op [0:3];  integer s, k;
    always @* begin
        rs[0] = u0[`U_RS1]; rs[1] = u0[`U_RS2]; rs[2] = u1[`U_RS1]; rs[3] = u1[`U_RS2];
        for (s = 0; s < 4; s = s + 1) begin
            op[s] = rf[rs[s]];
            for (k = 0; k < NB; k = k + 1) if (wb_v[k]  && wb_rd[k]  == rs[s]) op[s] = wb_y[k];
            for (k = 0; k < NB; k = k + 1) if (bus_v[k] && bus_rd[k] == rs[s]) op[s] = bus_y[k];
        end
    end

    // ---- ALU port assignment -------------------------------------------------------------------
    wire al0 = issue0 & (u0[`U_FU] == `FU_ALU), al1 = issue1 & (u1[`U_FU] == `FU_ALU);
    wire p0  = (N_ALU > 1) & ~a0_only0 & issue1 & a0_only1;               // slot 0 yields ALU0
    wire p1  = (N_ALU > 1) & on_alu(u0[`U_FU]) & ~p0;                     // slot 1 takes the other one

    assign drained = (rem == 0) & ~x_v0 & ~x_v1;

    always @(posedge clk) begin
        if (rst) begin
            halted <= 0; rem <= 0; x_v0 <= 0; x_v1 <= 0;
            m1_v <= 0; m2_v <= 0; m3_v <= 0; l1_v <= 0; l2_v <= 0; f1_v <= 0; f2_v <= 0; f3_v <= 0; f4_v <= 0;
            for (i = 0; i < NA; i = i + 1) a_v[i] <= 0;
            for (i = 0; i < NB; i = i + 1) wb_v[i] <= 0;
            for (i = 0; i < 48; i = i + 1) begin rf[i] <= 0; cnt[i] <= 0; end
        end else begin
            if (take_halt) halted <= 1;
            x_v0 <= issue0; x_v1 <= issue1;
            // scoreboard counters
            for (i = 0; i < 48; i = i + 1) if (cnt[i] != 0) cnt[i] <= cnt[i] - 3'd1;
            if (issue0 & u0[`U_WEN]) cnt[u0[`U_RD]] <= l0 - 3'd1;
            if (issue1 & u1[`U_WEN]) cnt[u1[`U_RD]] <= l1 - 3'd1;
            if      (issue1 && l1 > l0 && l1 > rem) rem <= l1 - 3'd1;
            else if (issue0 && l0 > rem)            rem <= l0 - 3'd1;
            else if (rem != 0)                      rem <= rem - 3'd1;
            // E stage 1
            for (i = 0; i < NA; i = i + 1) a_v[i] <= 0;
            if (al0) begin a_v[p0] <= 1; a_u[p0] <= u0; a_a[p0] <= op[0]; a_b[p0] <= op[1]; a_sl[p0] <= 0; end
            if (al1) begin a_v[p1] <= 1; a_u[p1] <= u1; a_a[p1] <= op[2]; a_b[p1] <= op[3]; a_sl[p1] <= 1; end
            m1_v <= 0; l1_v <= 0; f1_v <= 0;
            if (issue0) case (u0[`U_FU])
                `FU_MUL: begin m1_v <= 1; m1_u <= u0; m1_a <= op[0]; m1_b <= op[1]; m1_sl <= 0; end
                `FU_MEM: begin l1_v <= 1; l1_u <= u0; l1_a <= op[0]; l1_b <= op[1]; l1_sl <= 0; end
                `FU_FP:  begin f1_v <= 1; f1_u <= u0; f1_a <= op[0]; f1_b <= op[1]; f1_sl <= 0; end
                default: ;
            endcase
            if (issue1) case (u1[`U_FU])
                `FU_MUL: begin m1_v <= 1; m1_u <= u1; m1_a <= op[2]; m1_b <= op[3]; m1_sl <= 1; end
                `FU_MEM: begin l1_v <= 1; l1_u <= u1; l1_a <= op[2]; l1_b <= op[3]; l1_sl <= 1; end
                `FU_FP:  begin f1_v <= 1; f1_u <= u1; f1_a <= op[2]; f1_b <= op[3]; f1_sl <= 1; end
                default: ;
            endcase
            // later E stages
            m2_v <= m1_v & ~(kill1 & m1_sl); m2_u <= m1_u;  m3_v <= m2_v; m3_u <= m2_u;
            l2_v <= l1_v & ~(kill1 & l1_sl); l2_u <= l1_u;  l2_addr <= l1_a + l1_u[`U_IMM]; l2_d <= l1_b;
            f2_v <= f1_v & ~(kill1 & f1_sl); f2_u <= f1_u;  f3_v <= f2_v; f3_u <= f2_u; f4_v <= f3_v; f4_u <= f3_u;
            // W
            for (i = 0; i < NB; i = i + 1) begin
                wb_v[i] <= bus_v[i]; wb_rd[i] <= bus_rd[i]; wb_y[i] <= bus_y[i];
                if (wb_v[i]) rf[wb_rd[i]] <= wb_y[i];
            end
        end
    end
    assign dbg_val = rf[dbg_idx];

    // ---- event outputs ----------------------------------------------------------------------------
    assign ev_issue  = {issue1, issue0 & ~issue1};
    assign ev_commit = {1'b0, x_v0} + {1'b0, x_v1 & ~kill1};
    assign ev_fu     = {(issue0 & u0[`U_FU] == `FU_MEM) | (issue1 & u1[`U_FU] == `FU_MEM),
                        (issue0 & u0[`U_FU] == `FU_FP)  | (issue1 & u1[`U_FU] == `FU_FP), 2'b00,
                        (al0 & p0) | (al1 & p1),
                        (al0 & ~p0) | (al1 & ~p1) | (issue0 & u0[`U_FU] == `FU_MUL) | (issue1 & u1[`U_FU] == `FU_MUL)};
    assign ev_branch  = a_v[0] & (a_u[0][`U_BR] | a_u[0][`U_JALR]);
    assign ev_mispred = mispredict;
    assign ev_dep     = {3{issue0 & v1 & ~u1[`U_HALT]}} & {dep_waw, dep_war, dep_raw};
    always @* begin
        ev_cause0 = `SC_NONE; ev_cause1 = `SC_NONE;
        if (~issue0) begin
            if (mispredict | (~v0 & recovering)) ev_cause0 = `SC_BRANCH;
            else if (~v0 | halt0 | halted)       ev_cause0 = `SC_EMPTY;
            else if (raw0)                       ev_cause0 = `SC_RAW;
            else if (waw0)                       ev_cause0 = `SC_FALSE;
            else                                 ev_cause0 = `SC_ORDER;
        end else if (~issue1) begin
            if (~v1 | u1[`U_HALT])               ev_cause1 = `SC_EMPTY;
            else if (raw1)                       ev_cause1 = `SC_RAW;
            else if (res1)                       ev_cause1 = `SC_RES;
            else if (waw1)                       ev_cause1 = `SC_FALSE;
            else                                 ev_cause1 = `SC_ORDER;
        end
    end

`ifdef SIM
    // Trace: "I cyc pc unit slot" at issue, "C cyc pc" on the completion bus, "K cyc pc" when squashed
    integer tf, n; reg [31:0] cyc;
    initial tf = 0;
    always @(posedge clk) begin
        cyc <= rst ? 0 : cyc + 1;
        if (!rst && tf != 0) begin
            if (issue0) $fdisplay(tf, "I %0d %h %0d 0 %0d", cyc, u0[`U_PC], u0[`U_FU], p0);
            if (issue1) $fdisplay(tf, "I %0d %h %0d 1 %0d", cyc, u1[`U_PC], u1[`U_FU], p1);
            for (n = 0; n < NA; n = n + 1)
                if (a_v[n]) $fdisplay(tf, "%s %0d %h", (kill1 & a_sl[n]) ? "K" : "C", cyc, a_u[n][`U_PC]);
            if (kill1 & m1_v & m1_sl) $fdisplay(tf, "K %0d %h", cyc, m1_u[`U_PC]);
            if (kill1 & l1_v & l1_sl) $fdisplay(tf, "K %0d %h", cyc, l1_u[`U_PC]);
            if (kill1 & f1_v & f1_sl) $fdisplay(tf, "K %0d %h", cyc, f1_u[`U_PC]);
            if (m3_v) $fdisplay(tf, "C %0d %h", cyc, m3_u[`U_PC]);
            if (l2_v) $fdisplay(tf, "C %0d %h", cyc, l2_u[`U_PC]);
            if (f4_v) $fdisplay(tf, "C %0d %h", cyc, f4_u[`U_PC]);
        end
    end
`endif
endmodule
