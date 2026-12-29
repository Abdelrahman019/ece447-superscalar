// ---------------------------------------------------------------------------
// ooo_core.v : Milestone 3. Policy C: out-of-order issue and completion with
//   register renaming, a unified instruction window, a reorder buffer (ROB)
//   for in-order commit, and a store queue.
//
//   F  D | Rename/Dispatch | Issue (wakeup, select, operand read) | E | W | Commit
//
//   RENAME_EN = 0 keeps the same hardware but makes the select logic honour WAR
//   and WAW dependencies between architectural registers, i.e. it shows what
//   out-of-order issue achieves without renaming ("before" vs "after").
// ---------------------------------------------------------------------------
`include "defines.vh"
module ooo_core #(
    parameter N_ALU = 2, parameter BTFN = 1, parameter RENAME_EN = 1,
    parameter WIN   = 16,                 // instruction-window entries
    parameter RW    = 5,                  // log2(ROB entries)
    parameter NPHYS = 80,                 // physical registers (max 128)
    parameter NSQ   = 8,                  // store-queue entries (power of two)
    parameter NCK   = 4                   // branch checkpoints
) (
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
    localparam NROB = 1 << RW;
    localparam PW   = 7;
    localparam NL   = 48;                 // logical registers: 32 integer + 16 FP
    localparam NA   = N_ALU;
    localparam NB   = N_ALU + 3;
    localparam B_MUL = N_ALU, B_MEM = N_ALU + 1, B_FP = N_ALU + 2;

    function [2:0] lat(input [2:0] fu);
        case (fu)
            `FU_MUL: lat = `LAT_MUL;
            `FU_FP:  lat = `LAT_FP;
            `FU_MEM: lat = `LAT_MEM;
            default: lat = `LAT_ALU;
        endcase
    endfunction
    function on_alu(input [2:0] fu); on_alu = (fu == `FU_ALU) | (fu == `FU_MUL); endfunction

    // ======================= front end =========================================
    wire v0, v1, recovering;
    wire [`UW-1:0] u0, u1;
    wire [1:0] pop;
    wire mispredict;  wire [31:0] rpc;
    frontend #(.BTFN(BTFN)) fe (.clk(clk), .rst(rst), .iaddr0(iaddr0), .iaddr1(iaddr1),
        .idata0(idata0), .idata1(idata1), .redirect(mispredict), .redirect_pc(rpc),
        .pop(pop), .v0(v0), .v1(v1), .u0(u0), .u1(u1), .recovering(recovering));

    // ======================= rename state ======================================
    reg [PW-1:0]    rat   [0:NL-1];       // speculative map: logical -> physical
    reg [PW-1:0]    arat  [0:NL-1];       // committed map (architectural state)
    reg [NPHYS-1:0] free;                 // free list, one bit per physical register
    reg [31:0]      prf   [0:NPHYS-1];
    reg [NPHYS-1:0] pwait;                // producer dispatched but not yet issued
    reg [2:0]       pcnt  [0:NPHYS-1];    // cycles until value is on a bypass bus
    reg [NL*PW-1:0] ck_map [0:NCK-1];     // RAT snapshots, one per unresolved branch
    reg [NCK-1:0]   ck_v;

    // ======================= reorder buffer ====================================
    reg [NROB-1:0] r_v, r_done, r_wen, r_store, r_halt, r_ckv;
    reg [5:0]      r_ld  [0:NROB-1];
    reg [PW-1:0]   r_pd  [0:NROB-1], r_old [0:NROB-1];
    reg [1:0]      r_ck  [0:NROB-1];
    reg [31:0]     r_pc  [0:NROB-1];
    reg [RW-1:0]   head, tail;
    reg [RW:0]     rcount;
    function [RW-1:0] age(input [RW-1:0] idx, input [RW-1:0] h); age = idx - h; endfunction

    // ======================= store queue =======================================
    reg [NSQ-1:0] sq_v;
    reg [31:0]    sq_a [0:NSQ-1], sq_d [0:NSQ-1];
    reg [RW-1:0]  sq_rob [0:NSQ-1];
    reg [2:0]     sq_h, sq_t;

    // ======================= instruction window ================================
    reg [WIN-1:0] w_v;
    reg [`UW-1:0] w_u  [0:WIN-1];
    reg [PW-1:0]  w_p1 [0:WIN-1], w_p2 [0:WIN-1], w_pd [0:WIN-1];
    reg [RW-1:0]  w_r  [0:WIN-1];
    reg [2:0]     w_sq [0:WIN-1];

    // ======================= execution pipeline registers =======================
    reg            a_v [0:NA-1]; reg [`UW-1:0] a_u [0:NA-1]; reg [31:0] a_a [0:NA-1], a_b [0:NA-1];
    reg [PW-1:0]   a_p [0:NA-1]; reg [RW-1:0]  a_r [0:NA-1];
    reg            m_v [1:3];    reg [PW-1:0] m_p [1:3]; reg [RW-1:0] m_r [1:3]; reg m_w [1:3]; reg [31:0] m1_a, m1_b;
    reg            f_v [1:4];    reg [PW-1:0] f_p [1:4]; reg [RW-1:0] f_r [1:4]; reg f_mul; reg [31:0] f1_a, f1_b;
    reg            l1_v, l2_v;   reg [`UW-1:0] l1_u; reg [31:0] l1_a, l1_b, l2_addr;
    reg [PW-1:0]   l1_p, l2_p;   reg [RW-1:0] l1_r, l2_r; reg [2:0] l1_sq; reg l2_w;

    // ======================= branch resolution ==================================
    wire [31:0] a_y [0:NA-1];  wire a_mp [0:NA-1];  wire [31:0] a_rpc [0:NA-1];
    genvar g;
    generate for (g = 0; g < NA; g = g + 1) begin : g_alu
        alu u_alu (.uop(a_u[g]), .a(a_a[g]), .b(a_b[g]), .y(a_y[g]), .mispredict(a_mp[g]), .redirect_pc(a_rpc[g]));
    end endgenerate
    assign mispredict = a_v[0] & a_mp[0];
    assign rpc        = a_rpc[0];
    wire [RW-1:0] br_age = age(a_r[0], head);
    // An instruction is squashed when it is younger than the mispredicted branch
    function squash(input mp, input [RW-1:0] r, input [RW-1:0] h, input [RW-1:0] ba);
        reg [RW-1:0] d;
        begin d = r - h; squash = mp & (d > ba); end
    endfunction
    `define SQ(r) squash(mispredict, r, head, br_age)

    wire [31:0] mul_y, fp_y;
    mul_pipe u_mul (.clk(clk), .a(m1_a), .b(m1_b), .y(mul_y));
    fpu      u_fpu (.clk(clk), .is_mul(f_mul), .a(f1_a), .b(f1_b), .y(fp_y));

    // ======================= load data: memory or youngest older store ==========
    assign draddr = l2_addr;
    reg [31:0] ld_y; reg hit; reg [RW-1:0] best, sa; integer q;
    always @* begin
        ld_y = drdata; hit = 0; best = 0; sa = 0;
        for (q = 0; q < NSQ; q = q + 1) begin
            sa = age(sq_rob[q], head);
            if (sq_v[q] && sa < age(l2_r, head) && sq_a[q][31:2] == l2_addr[31:2] && (!hit || sa > best)) begin
                hit = 1; best = sa; ld_y = sq_d[q];
            end
        end
    end

    // ======================= result buses =======================================
    reg          bus_v [0:NB-1]; reg bus_w [0:NB-1]; reg [PW-1:0] bus_p [0:NB-1]; reg [RW-1:0] bus_r [0:NB-1]; reg [31:0] bus_y [0:NB-1];
    reg          wb_v  [0:NB-1]; reg wb_w  [0:NB-1]; reg [PW-1:0] wb_p  [0:NB-1]; reg [RW-1:0] wb_r  [0:NB-1]; reg [31:0] wb_y  [0:NB-1];
    integer j;
    always @* begin
        for (j = 0; j < NA; j = j + 1) begin
            bus_v[j] = a_v[j] & ~`SQ(a_r[j]); bus_w[j] = a_u[j][`U_WEN];
            bus_p[j] = a_p[j]; bus_r[j] = a_r[j]; bus_y[j] = a_y[j];
        end
        bus_v[B_MUL] = m_v[3] & ~`SQ(m_r[3]); bus_w[B_MUL] = m_w[3]; bus_p[B_MUL] = m_p[3]; bus_r[B_MUL] = m_r[3]; bus_y[B_MUL] = mul_y;
        bus_v[B_MEM] = l2_v   & ~`SQ(l2_r);   bus_w[B_MEM] = l2_w;   bus_p[B_MEM] = l2_p;   bus_r[B_MEM] = l2_r;   bus_y[B_MEM] = ld_y;
        bus_v[B_FP]  = f_v[4] & ~`SQ(f_r[4]); bus_w[B_FP]  = 1'b1;   bus_p[B_FP]  = f_p[4]; bus_r[B_FP]  = f_r[4]; bus_y[B_FP]  = fp_y;
    end

    // ======================= commit (up to 2, at most one store) =================
    wire [RW-1:0] h1 = head + 1'b1;
    wire c0 = ~halted & r_v[head] & r_done[head];
    wire c1 = c0 & ~r_halt[head] & r_v[h1] & r_done[h1] & ~(r_store[head] & r_store[h1]);
    wire cs = (c0 & r_store[head]) | (c1 & r_store[h1]);
    assign dwe    = cs;
    assign dwaddr = sq_a[sq_h];
    assign dwdata = sq_d[sq_h];

    // ======================= wakeup ==============================================
    wire [NPHYS-1:0] pready;
    generate for (g = 0; g < NPHYS; g = g + 1) begin : g_rdy
        assign pready[g] = ~pwait[g] & (pcnt[g] == 0);
    end endgenerate

    reg [WIN-1:0] w_src, w_ord, w_false, w_req;
    reg [RW-1:0]  w_age [0:WIN-1];
    integer x, y;
    always @* begin
        for (x = 0; x < WIN; x = x + 1) begin
            w_age[x]   = age(w_r[x], head);
            w_src[x]   = (~w_u[x][`U_USE1] | pready[w_p1[x]]) & (~w_u[x][`U_USE2] | pready[w_p2[x]]);
            w_ord[x]   = 0;
            w_false[x] = 0;
        end
        for (x = 0; x < WIN; x = x + 1) begin
            // a load waits until every older store has issued (its address is then known)
            for (y = 0; y < WIN; y = y + 1)
                if (w_v[y] & w_u[y][`U_STORE] & w_u[x][`U_LOAD] & (w_age[y] < w_age[x])) w_ord[x] = 1;
            if (RENAME_EN == 0 && w_u[x][`U_WEN]) begin
                for (y = 0; y < WIN; y = y + 1)      // WAR: an older instruction still has to read it
                    if (w_v[y] & (w_age[y] < w_age[x]) &
                        ((w_u[y][`U_USE1] & w_u[y][`U_RS1] == w_u[x][`U_RD]) |
                         (w_u[y][`U_USE2] & w_u[y][`U_RS2] == w_u[x][`U_RD]))) w_false[x] = 1;
                for (y = 0; y < NROB; y = y + 1)     // WAW: an older write has not completed
                    if (r_v[y] & r_wen[y] & (r_ld[y] == w_u[x][`U_RD]) &
                        (age(y[RW-1:0], head) < w_age[x]) & ~pready[r_pd[y]]) w_false[x] = 1;
            end
        end
        for (x = 0; x < WIN; x = x + 1)
            w_req[x] = w_v[x] & w_src[x] & ~w_ord[x] & ~w_false[x] & ~`SQ(w_r[x]);
    end

    // ======================= select: oldest first, two picks ======================
    function a0_only(input [`UW-1:0] u); a0_only = (u[`U_FU] == `FU_MUL) | u[`U_BR] | u[`U_JALR]; endfunction
    function conflict(input [`UW-1:0] p, input [`UW-1:0] r);
        conflict = (p[`U_FU] == `FU_FP  & r[`U_FU] == `FU_FP)  |
                   (p[`U_FU] == `FU_MEM & r[`U_FU] == `FU_MEM) |
                   (a0_only(p) & a0_only(r)) |
                   ((N_ALU < 2) & on_alu(p[`U_FU]) & on_alu(r[`U_FU]));
    endfunction
    reg s0, s1; integer i0, i1; integer z; reg res_block;
    always @* begin
        s0 = 0; i0 = 0; s1 = 0; i1 = 0; res_block = 0;
        for (z = 0; z < WIN; z = z + 1)
            if (w_req[z] && (!s0 || w_age[z] < w_age[i0])) begin s0 = 1; i0 = z; end
        for (z = 0; z < WIN; z = z + 1)
            if (s0 && w_req[z] && z != i0) begin
                if (conflict(w_u[i0], w_u[z])) res_block = 1;
                else if (!s1 || w_age[z] < w_age[i1]) begin s1 = 1; i1 = z; end
            end
    end
    wire [`UW-1:0] su0 = w_u[i0], su1 = w_u[i1];
    wire [2:0] l0 = lat(su0[`U_FU]), l1 = lat(su1[`U_FU]);

    // ======================= operand read with bypass =============================
    reg [PW-1:0] rs [0:3]; reg [31:0] op [0:3]; integer s, k;
    always @* begin
        rs[0] = w_p1[i0]; rs[1] = w_p2[i0]; rs[2] = w_p1[i1]; rs[3] = w_p2[i1];
        for (s = 0; s < 4; s = s + 1) begin
            op[s] = prf[rs[s]];
            for (k = 0; k < NB; k = k + 1) if (wb_v[k]  && wb_w[k]  && wb_p[k]  == rs[s]) op[s] = wb_y[k];
            for (k = 0; k < NB; k = k + 1) if (bus_v[k] && bus_w[k] && bus_p[k] == rs[s]) op[s] = bus_y[k];
        end
    end
    wire al0 = s0 & (su0[`U_FU] == `FU_ALU), al1 = s1 & (su1[`U_FU] == `FU_ALU);
    wire p0  = (N_ALU > 1) & ~a0_only(su0) & s1 & a0_only(su1);
    wire p1  = (N_ALU > 1) & on_alu(su0[`U_FU]) & ~p0;

    // ======================= rename / dispatch =====================================
    // lowest and second-lowest free physical register, window slot and checkpoint
    reg [PW-1:0] n0, n1; reg fp0, fp1; integer e;
    reg fw0, fw1; integer iw0, iw1;
    reg fck; reg [1:0] ick;
    always @* begin
        n0 = 0; n1 = 0; fp0 = 0; fp1 = 0; iw0 = 0; iw1 = 0; fw0 = 0; fw1 = 0; fck = 0; ick = 0;
        for (e = 0; e < NPHYS; e = e + 1)
            if (free[e]) begin
                if (!fp0) begin fp0 = 1; n0 = e; end else if (!fp1) begin fp1 = 1; n1 = e; end
            end
        for (e = 0; e < WIN; e = e + 1)
            if (!w_v[e]) begin
                if (!fw0) begin fw0 = 1; iw0 = e; end else if (!fw1) begin fw1 = 1; iw1 = e; end
            end
        for (e = 0; e < NCK; e = e + 1) if (!ck_v[e] && !fck) begin fck = 1; ick = e; end
    end
    wire b0 = u0[`U_BR] | u0[`U_JALR], b1 = u1[`U_BR] | u1[`U_JALR];
    wire st0 = u0[`U_STORE], st1 = u1[`U_STORE];
    wire hl0 = u0[`U_HALT], hl1 = u1[`U_HALT];
    reg  stop;                                    // a HALT has been dispatched
    wire sq_ok0 = ~sq_v[sq_t], sq_ok1 = ~sq_v[sq_t + 3'd1];
    wire d0 = v0 & ~mispredict & ~stop & ~halted & (rcount <= NROB-1) & fw0 &
              (~u0[`U_WEN] | fp0) & (~b0 | fck) & (~st0 | sq_ok0);
    wire d1 = d0 & v1 & ~hl0 & (rcount <= NROB-2) & fw1 &
              (~u1[`U_WEN] | fp1) & ~(b0 & b1) & (~b1 | fck) & (~st1 | (st0 ? sq_ok1 : sq_ok0));
    assign pop = d1 ? 2'd2 : d0 ? 2'd1 : 2'd0;

    // dependency check between the two instructions being renamed
    wire x_raw1 = u0[`U_WEN] & u1[`U_RS1] == u0[`U_RD];
    wire x_raw2 = u0[`U_WEN] & u1[`U_RS2] == u0[`U_RD];
    wire x_waw  = u0[`U_WEN] & u1[`U_WEN] & u1[`U_RD] == u0[`U_RD];
    wire x_war  = u1[`U_WEN] & ((u0[`U_USE1] & u0[`U_RS1] == u1[`U_RD]) | (u0[`U_USE2] & u0[`U_RS2] == u1[`U_RD]));
    wire [PW-1:0] s01 = rat[u0[`U_RS1]], s02 = rat[u0[`U_RS2]];
    wire [PW-1:0] s11 = x_raw1 ? n0 : rat[u1[`U_RS1]];     // slot 1 sees slot 0's new mapping
    wire [PW-1:0] s12 = x_raw2 ? n0 : rat[u1[`U_RS2]];
    wire [PW-1:0] o0  = rat[u0[`U_RD]];
    wire [PW-1:0] o1  = x_waw ? n0 : rat[u1[`U_RD]];
    wire [RW-1:0] t1  = tail + 1'b1;

    reg [NL*PW-1:0] map_flat, map0, map1;         // RAT now, after slot 0, after slot 1
    integer c;
    always @* begin
        for (c = 0; c < NL; c = c + 1) map_flat[c*PW +: PW] = rat[c];
        map0 = map_flat;
        if (u0[`U_WEN]) map0[u0[`U_RD]*PW +: PW] = n0;
        map1 = map0;
        if (u1[`U_WEN]) map1[u1[`U_RD]*PW +: PW] = n1;
    end

    // ======================= sequential state ========================================
    integer i;
    reg [2:0] nsq_kill;
    reg [NPHYS-1:0] nfree;                        // next free list, built up in order
    always @(posedge clk) begin
        if (rst) begin
            halted <= 0; stop <= 0; head <= 0; tail <= 0; rcount <= 0; r_v <= 0; r_done <= 0; r_ckv <= 0;
            r_wen <= 0; r_store <= 0; r_halt <= 0;
            w_v <= 0; sq_v <= 0; sq_h <= 0; sq_t <= 0; ck_v <= 0; pwait <= 0;
            l1_v <= 0; l2_v <= 0;
            for (i = 0; i < NPHYS; i = i + 1) begin prf[i] <= 0; pcnt[i] <= 0; free[i] <= (i >= NL); end
            for (i = 0; i < NL; i = i + 1) begin rat[i] <= i; arat[i] <= i; end
            for (i = 0; i < NA; i = i + 1) a_v[i] <= 0;
            for (i = 1; i <= 3; i = i + 1) m_v[i] <= 0;
            for (i = 1; i <= 4; i = i + 1) f_v[i] <= 0;
            for (i = 0; i < NB; i = i + 1) wb_v[i] <= 0;
        end else begin
            nfree = free; nsq_kill = 0;
            // ---- commit -------------------------------------------------------------
            if (c0) begin
                r_v[head] <= 0;
                if (r_halt[head]) halted <= 1;
                if (r_wen[head]) begin arat[r_ld[head]] <= r_pd[head]; nfree[r_old[head]] = 1; end
            end
            if (c1) begin
                r_v[h1] <= 0;
                if (r_halt[h1]) halted <= 1;
                if (r_wen[h1]) begin arat[r_ld[h1]] <= r_pd[h1]; nfree[r_old[h1]] = 1; end
            end
            if (cs) begin sq_v[sq_h] <= 0; sq_h <= sq_h + 3'd1; end
            head <= c1 ? head + 2'd2 : c0 ? h1 : head;

            // ---- wakeup counters ------------------------------------------------------
            for (i = 0; i < NPHYS; i = i + 1) if (pcnt[i] != 0) pcnt[i] <= pcnt[i] - 3'd1;

            // ---- issue ------------------------------------------------------------------
            for (i = 0; i < NA; i = i + 1) a_v[i] <= 0;
            m_v[1] <= 0; l1_v <= 0; f_v[1] <= 0;
            if (s0) begin
                w_v[i0] <= 0;
                if (su0[`U_WEN]) begin pwait[w_pd[i0]] <= 0; pcnt[w_pd[i0]] <= l0 - 3'd1; end
                case (su0[`U_FU])
                    `FU_ALU: begin a_v[p0] <= 1; a_u[p0] <= su0; a_a[p0] <= op[0]; a_b[p0] <= op[1]; a_p[p0] <= w_pd[i0]; a_r[p0] <= w_r[i0]; end
                    `FU_MUL: begin m_v[1] <= 1; m1_a <= op[0]; m1_b <= op[1]; m_p[1] <= w_pd[i0]; m_r[1] <= w_r[i0]; m_w[1] <= su0[`U_WEN]; end
                    `FU_MEM: begin l1_v <= 1; l1_u <= su0; l1_a <= op[0]; l1_b <= op[1]; l1_p <= w_pd[i0]; l1_r <= w_r[i0]; l1_sq <= w_sq[i0]; end
                    default: begin f_v[1] <= 1; f_mul <= su0[`U_FPMUL]; f1_a <= op[0]; f1_b <= op[1]; f_p[1] <= w_pd[i0]; f_r[1] <= w_r[i0]; end
                endcase
            end
            if (s1) begin
                w_v[i1] <= 0;
                if (su1[`U_WEN]) begin pwait[w_pd[i1]] <= 0; pcnt[w_pd[i1]] <= l1 - 3'd1; end
                case (su1[`U_FU])
                    `FU_ALU: begin a_v[p1] <= 1; a_u[p1] <= su1; a_a[p1] <= op[2]; a_b[p1] <= op[3]; a_p[p1] <= w_pd[i1]; a_r[p1] <= w_r[i1]; end
                    `FU_MUL: begin m_v[1] <= 1; m1_a <= op[2]; m1_b <= op[3]; m_p[1] <= w_pd[i1]; m_r[1] <= w_r[i1]; m_w[1] <= su1[`U_WEN]; end
                    `FU_MEM: begin l1_v <= 1; l1_u <= su1; l1_a <= op[2]; l1_b <= op[3]; l1_p <= w_pd[i1]; l1_r <= w_r[i1]; l1_sq <= w_sq[i1]; end
                    default: begin f_v[1] <= 1; f_mul <= su1[`U_FPMUL]; f1_a <= op[2]; f1_b <= op[3]; f_p[1] <= w_pd[i1]; f_r[1] <= w_r[i1]; end
                endcase
            end

            // ---- execute --------------------------------------------------------------------
            for (i = 2; i <= 3; i = i + 1) begin
                m_v[i] <= m_v[i-1] & ~`SQ(m_r[i-1]); m_p[i] <= m_p[i-1]; m_r[i] <= m_r[i-1]; m_w[i] <= m_w[i-1];
            end
            for (i = 2; i <= 4; i = i + 1) begin
                f_v[i] <= f_v[i-1] & ~`SQ(f_r[i-1]); f_p[i] <= f_p[i-1]; f_r[i] <= f_r[i-1];
            end
            l2_v <= l1_v & ~`SQ(l1_r); l2_p <= l1_p; l2_r <= l1_r; l2_w <= l1_u[`U_WEN];
            l2_addr <= l1_a + l1_u[`U_IMM];
            if (l1_v & l1_u[`U_STORE]) begin sq_a[l1_sq] <= l1_a + l1_u[`U_IMM]; sq_d[l1_sq] <= l1_b; end

            // ---- write-back: value to the PRF, completion to the ROB ---------------------------
            for (i = 0; i < NB; i = i + 1) begin
                wb_v[i] <= bus_v[i]; wb_w[i] <= bus_w[i]; wb_p[i] <= bus_p[i]; wb_r[i] <= bus_r[i]; wb_y[i] <= bus_y[i];
                if (wb_v[i]) begin
                    r_done[wb_r[i]] <= 1;
                    if (wb_w[i]) prf[wb_p[i]] <= wb_y[i];
                end
            end
            // a resolved branch gives its checkpoint back
            if (a_v[0] & (a_u[0][`U_BR] | a_u[0][`U_JALR])) begin
                ck_v[r_ck[a_r[0]]] <= 0; r_ckv[a_r[0]] <= 0;
            end

            // ---- misprediction recovery ----------------------------------------------------------
            if (mispredict) begin
                for (i = 0; i < NL; i = i + 1) rat[i] <= ck_map[r_ck[a_r[0]]][i*PW +: PW];
                for (i = 0; i < NROB; i = i + 1)
                    if (r_v[i] & `SQ(i[RW-1:0])) begin
                        r_v[i] <= 0;
                        if (r_wen[i]) nfree[r_pd[i]] = 1;
                        if (r_ckv[i]) ck_v[r_ck[i]] <= 0;
                    end
                for (i = 0; i < WIN; i = i + 1) if (`SQ(w_r[i])) w_v[i] <= 0;
                for (i = 0; i < NSQ; i = i + 1)
                    if (sq_v[i] & `SQ(sq_rob[i])) begin sq_v[i] <= 0; nsq_kill = nsq_kill + 3'd1; end
                sq_t   <= sq_t - nsq_kill;           // all eight squashed: queue was full, pointer unchanged
                tail   <= a_r[0] + 1'b1;
                rcount <= {1'b0, br_age} + 1'b1 - c0 - c1;
                stop   <= 0;
            end else begin
            // ---- dispatch ------------------------------------------------------------------------------
                if (d0) begin
                    r_v[tail] <= 1; r_done[tail] <= hl0; r_wen[tail] <= u0[`U_WEN]; r_store[tail] <= st0;
                    r_halt[tail] <= hl0; r_ckv[tail] <= b0; r_ck[tail] <= ick; r_ld[tail] <= u0[`U_RD];
                    r_pd[tail] <= n0; r_old[tail] <= o0; r_pc[tail] <= u0[`U_PC];
                    if (u0[`U_WEN]) begin rat[u0[`U_RD]] <= n0; nfree[n0] = 0; pwait[n0] <= 1; end
                    if (hl0) stop <= 1;
                    else begin
                        w_v[iw0] <= 1; w_u[iw0] <= u0; w_p1[iw0] <= s01; w_p2[iw0] <= s02;
                        w_pd[iw0] <= n0; w_r[iw0] <= tail; w_sq[iw0] <= sq_t;
                    end
                    if (st0) begin sq_v[sq_t] <= 1; sq_rob[sq_t] <= tail; end
                    if (b0) begin ck_v[ick] <= 1; ck_map[ick] <= map0; end
                end
                if (d1) begin
                    r_v[t1] <= 1; r_done[t1] <= hl1; r_wen[t1] <= u1[`U_WEN]; r_store[t1] <= st1;
                    r_halt[t1] <= hl1; r_ckv[t1] <= b1; r_ck[t1] <= ick; r_ld[t1] <= u1[`U_RD];
                    r_pd[t1] <= n1; r_old[t1] <= o1; r_pc[t1] <= u1[`U_PC];
                    if (u1[`U_WEN]) begin rat[u1[`U_RD]] <= n1; nfree[n1] = 0; pwait[n1] <= 1; end
                    if (hl1) stop <= 1;
                    else begin
                        w_v[iw1] <= 1; w_u[iw1] <= u1; w_p1[iw1] <= s11; w_p2[iw1] <= s12;
                        w_pd[iw1] <= n1; w_r[iw1] <= t1; w_sq[iw1] <= st0 ? sq_t + 3'd1 : sq_t;
                    end
                    if (st1) begin sq_v[st0 ? sq_t + 3'd1 : sq_t] <= 1; sq_rob[st0 ? sq_t + 3'd1 : sq_t] <= t1; end
                    if (b1) begin ck_v[ick] <= 1; ck_map[ick] <= map1; end
                end
                sq_t   <= sq_t + (d0 & st0) + (d1 & st1);
                tail   <= tail + d0 + d1;
                rcount <= rcount + d0 + d1 - c0 - c1;
            end
            free <= nfree;
        end
    end
    assign dbg_val = prf[arat[dbg_idx]];

    // ======================= event outputs ==================================================================
    assign ev_issue  = {s1, s0 & ~s1};
    assign ev_commit = {1'b0, c0 & ~r_halt[head]} + {1'b0, c1 & ~r_halt[h1]};
    assign ev_fu     = {(s0 & su0[`U_FU] == `FU_MEM) | (s1 & su1[`U_FU] == `FU_MEM),
                        (s0 & su0[`U_FU] == `FU_FP)  | (s1 & su1[`U_FU] == `FU_FP), 2'b00,
                        (al0 & p0) | (al1 & p1),
                        (al0 & ~p0) | (al1 & ~p1) | (s0 & su0[`U_FU] == `FU_MUL) | (s1 & su1[`U_FU] == `FU_MUL)};
    assign ev_branch  = a_v[0] & (a_u[0][`U_BR] | a_u[0][`U_JALR]);
    assign ev_mispred = mispredict;
    assign ev_dep     = {3{d1}} & {x_waw, x_war, (x_raw1 & u1[`U_USE1]) | (x_raw2 & u1[`U_USE2])};
    // For a lost issue slot, blame the oldest instruction that is still waiting.
    reg refill;                                   // from a misprediction until the window is refilled
    always @(posedge clk) refill <= ~rst & (mispredict | (refill & ~d0));
    reg ow; integer io, w;
    reg [2:0] why;
    always @* begin
        ow = 0; io = 0;
        for (w = 0; w < WIN; w = w + 1)
            if (w_v[w] && !(s0 && w == i0) && !`SQ(w_r[w]) && (!ow || w_age[w] < w_age[io])) begin ow = 1; io = w; end
        if (!ow)              why = (mispredict | refill) ? `SC_BRANCH : `SC_EMPTY;
        else if (res_block)   why = `SC_RES;
        else if (~w_src[io])  why = `SC_RAW;
        else if (w_false[io]) why = `SC_FALSE;
        else                  why = `SC_ORDER;
        ev_cause0 = s0 ? `SC_NONE : why;
        ev_cause1 = (s0 & ~s1) ? why : `SC_NONE;
    end

`ifdef SIM
    // Trace: D dispatch (with renaming), I issue, C completion, T commit; entries are named by ROB index
    integer tf, n; reg [31:0] cyc;
    initial tf = 0;
    always @(posedge clk) begin
        cyc <= rst ? 0 : cyc + 1;
        if (!rst && tf != 0) begin
            if (c0) $fdisplay(tf, "T %0d %0d", cyc, head);
            if (c1) $fdisplay(tf, "T %0d %0d", cyc, h1);
            for (n = 0; n < NB; n = n + 1) if (bus_v[n]) $fdisplay(tf, "C %0d %0d", cyc, bus_r[n]);
            if (s0) $fdisplay(tf, "I %0d %0d %0d 0 %0d", cyc, w_r[i0], su0[`U_FU], p0);
            if (s1) $fdisplay(tf, "I %0d %0d %0d 1 %0d", cyc, w_r[i1], su1[`U_FU], p1);
            if (d0) $fdisplay(tf, "D %0d %0d %h %0d %0d %0d %0d", cyc, tail, u0[`U_PC], s01, s02, u0[`U_WEN] ? n0 : 0, o0);
            if (d1) $fdisplay(tf, "D %0d %0d %h %0d %0d %0d %0d", cyc, t1,   u1[`U_PC], s11, s12, u1[`U_WEN] ? n1 : 0, o1);
        end
    end
`endif
    `undef SQ
endmodule
