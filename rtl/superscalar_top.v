// ---------------------------------------------------------------------------
// superscalar_top.v : one top level, issue policy chosen by a parameter
//   POLICY = 0 scalar baseline            (Milestone 1)
//   POLICY = 1 A: in-order issue, in-order completion        (Milestone 2)
//   POLICY = 2 B: in-order issue, out-of-order completion    (Milestone 2)
//   POLICY = 3 C: out-of-order issue and completion, renaming (Milestone 3)
// ---------------------------------------------------------------------------
module superscalar_top #(
    parameter POLICY = 3, parameter N_ALU = 2, parameter WIN = 16, parameter BTFN = 1,
    parameter RENAME_EN = 1, parameter RW = 5, parameter NPHYS = 80, parameter AW = 12
) (
    input  wire        clk, rst,
    output wire        halted,
    input  wire [5:0]  dbg_idx,          // architectural register read port (debug)
    output wire [31:0] dbg_val,
    output wire [1:0]  ev_issue, ev_commit,
    output wire [2:0]  ev_cause0, ev_cause1,
    output wire [5:0]  ev_fu,
    output wire        ev_branch, ev_mispred,
    output wire [2:0]  ev_dep
);
    wire [31:0] ia0, ia1, id0, id1, dra, drd, dwa, dwd;  wire dwe;
    imem #(.AW(AW)) u_imem (.addr0(ia0), .addr1(ia1), .data0(id0), .data1(id1));
    dmem #(.AW(AW)) u_dmem (.clk(clk), .raddr(dra), .rdata(drd), .we(dwe), .waddr(dwa), .wdata(dwd));
`define CORE_PORTS .clk(clk), .rst(rst), .iaddr0(ia0), .iaddr1(ia1), .idata0(id0), .idata1(id1), \
    .draddr(dra), .drdata(drd), .dwe(dwe), .dwaddr(dwa), .dwdata(dwd), .halted(halted), \
    .dbg_idx(dbg_idx), .dbg_val(dbg_val), .ev_issue(ev_issue), .ev_commit(ev_commit), \
    .ev_cause0(ev_cause0), .ev_cause1(ev_cause1), .ev_fu(ev_fu), .ev_branch(ev_branch), \
    .ev_mispred(ev_mispred), .ev_dep(ev_dep)
    generate
        if (POLICY == 0) begin : g_scalar
            scalar_core #(.BTFN(BTFN)) core (`CORE_PORTS);
        end else if (POLICY == 3) begin : g_ooo
            ooo_core #(.N_ALU(N_ALU), .BTFN(BTFN), .RENAME_EN(RENAME_EN), .WIN(WIN), .RW(RW), .NPHYS(NPHYS))
                core (`CORE_PORTS);
        end else begin : g_inorder
            inorder_core #(.POLICY_A(POLICY == 1), .N_ALU(N_ALU), .BTFN(BTFN)) core (`CORE_PORTS);
        end
    endgenerate
`undef CORE_PORTS
endmodule
