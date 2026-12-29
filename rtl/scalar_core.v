// ---------------------------------------------------------------------------
// scalar_core.v : Milestone 1 baseline. Classic 5-stage IF ID EX MEM WB
//   Full forwarding (MEM->EX, WB->EX), one-cycle load-use stall, static branch
//   prediction, branches resolved in EX (2-cycle penalty). MUL and FP reuse the
//   superscalar core's units but hold EX until the result is ready.
// ---------------------------------------------------------------------------
`include "defines.vh"
module scalar_core #(parameter BTFN = 1) (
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
    output wire [2:0]  ev_cause0, ev_cause1,
    output wire [5:0]  ev_fu,
    output wire        ev_branch, ev_mispred,
    output wire [2:0]  ev_dep
);
    integer i;
    reg [31:0] rf [0:47];

    // ---- IF -------------------------------------------------------------------
    reg  [31:0] pc;
    wire        pt;  wire [31:0] ptgt;
    assign iaddr0 = pc;
    assign iaddr1 = pc + 32'd4;           // second port unused by the scalar core
    predictor #(.BTFN(BTFN)) pred (.instr(idata0), .pc(pc), .taken(pt), .target(ptgt));
    reg         ifid_v, ifid_t;
    reg  [31:0] ifid_i, ifid_pc;

    // ---- ID -------------------------------------------------------------------
    wire [`UW-1:0] id_u;
    decoder dec (.instr(ifid_i), .pc(ifid_pc), .ptaken(ifid_t), .uop(id_u));

    // ---- pipeline registers -----------------------------------------------------
    reg            ex_v;   reg [`UW-1:0] ex_u;  reg [31:0] ex_a, ex_b;  reg [2:0] ex_cnt;
    reg            mem_v;  reg [`UW-1:0] mem_u; reg [31:0] mem_y, mem_sd;
    reg            wb_v;   reg [`UW-1:0] wb_u;  reg [31:0] wb_y;

    wire wb_we = wb_v & wb_u[`U_WEN];
    // Register read in ID sees the value being written in WB this cycle
    wire [31:0] id_a = (wb_we && wb_u[`U_RD] == id_u[`U_RS1]) ? wb_y : rf[id_u[`U_RS1]];
    wire [31:0] id_b = (wb_we && wb_u[`U_RD] == id_u[`U_RS2]) ? wb_y : rf[id_u[`U_RS2]];

    // ---- EX -------------------------------------------------------------------
    wire mem_fw = mem_v & mem_u[`U_WEN] & ~mem_u[`U_LOAD];
    wire [31:0] fa = (mem_fw && mem_u[`U_RD] == ex_u[`U_RS1]) ? mem_y :
                     (wb_we  && wb_u[`U_RD]  == ex_u[`U_RS1]) ? wb_y  : ex_a;
    wire [31:0] fb = (mem_fw && mem_u[`U_RD] == ex_u[`U_RS2]) ? mem_y :
                     (wb_we  && wb_u[`U_RD]  == ex_u[`U_RS2]) ? wb_y  : ex_b;
    wire [31:0] alu_y, rpc, mul_y, fp_y;  wire misp_raw;
    alu      u_alu (.uop(ex_u), .a(fa), .b(fb), .y(alu_y), .mispredict(misp_raw), .redirect_pc(rpc));
    mul_pipe u_mul (.clk(clk), .a(fa), .b(fb), .y(mul_y));
    fpu      u_fpu (.clk(clk), .is_mul(ex_u[`U_FPMUL]), .a(fa), .b(fb), .y(fp_y));
    wire is_mul = (ex_u[`U_FU] == `FU_MUL), is_fp = (ex_u[`U_FU] == `FU_FP);
    wire [2:0] ex_need = is_mul ? `LAT_MUL : is_fp ? `LAT_FP : 3'd1;
    wire ex_done  = ex_v & (ex_cnt == ex_need);     // ex_cnt counts cycles spent in EX, from 1
    wire ex_stall = ex_v & ~ex_done;
    wire redirect = ex_done & misp_raw & (ex_u[`U_FU] == `FU_ALU);
    wire [31:0] ex_y = is_mul ? mul_y : is_fp ? fp_y :
                       (ex_u[`U_FU] == `FU_MEM) ? fa + ex_u[`U_IMM] : alu_y;

    // ---- hazards ----------------------------------------------------------------
    wire load_use = ifid_v & ex_v & ex_u[`U_LOAD] & ex_u[`U_WEN] &
                    ((id_u[`U_USE1] & id_u[`U_RS1] == ex_u[`U_RD]) |
                     (id_u[`U_USE2] & id_u[`U_RS2] == ex_u[`U_RD]));
    wire halt_seen = (ex_v & ex_u[`U_HALT]) | (mem_v & mem_u[`U_HALT]) | (wb_v & wb_u[`U_HALT]) | halted;
    wire id_go = ifid_v & ~ex_stall & ~load_use & ~redirect & ~halt_seen;

    // ---- MEM --------------------------------------------------------------------
    assign draddr = mem_y;
    assign dwe    = mem_v & mem_u[`U_STORE];
    assign dwaddr = mem_y;
    assign dwdata = mem_sd;

    always @(posedge clk) begin
        if (rst) begin
            pc <= 0; ifid_v <= 0; ex_v <= 0; mem_v <= 0; wb_v <= 0; halted <= 0; ex_cnt <= 1;
            for (i = 0; i < 48; i = i + 1) rf[i] <= 0;
        end else begin
            // IF
            if (redirect) begin pc <= rpc; ifid_v <= 0; end
            else if (~ifid_v | id_go) begin
                ifid_v <= 1; ifid_i <= idata0; ifid_pc <= pc; ifid_t <= pt;
                pc <= pt ? ptgt : pc + 32'd4;
            end
            // ID -> EX
            if (~ex_stall) begin
                ex_v <= id_go; ex_u <= id_u; ex_a <= id_a; ex_b <= id_b; ex_cnt <= 1;
            end else ex_cnt <= ex_cnt + 3'd1;
            // EX -> MEM -> WB
            mem_v <= ex_done; mem_u <= ex_u; mem_y <= ex_y; mem_sd <= fb;
            wb_v  <= mem_v;   wb_u  <= mem_u; wb_y <= mem_u[`U_LOAD] ? drdata : mem_y;
            if (wb_we) rf[wb_u[`U_RD]] <= wb_y;
            if (wb_v & wb_u[`U_HALT]) halted <= 1;
        end
    end
    assign dbg_val = rf[dbg_idx];

    // ---- event outputs for the testbench ------------------------------------------
    reg recovering;
    always @(posedge clk) if (rst) recovering <= 0; else recovering <= redirect | (recovering & ~ifid_v);
    assign ev_issue   = {1'b0, id_go & ~id_u[`U_HALT]};
    assign ev_commit  = {1'b0, wb_v & ~wb_u[`U_HALT]};
    assign ev_cause0  = id_go ? `SC_NONE : (redirect | (recovering & ~ifid_v)) ? `SC_BRANCH :
                        halt_seen ? `SC_EMPTY : ex_stall ? `SC_RES : load_use ? `SC_RAW : `SC_EMPTY;
    assign ev_cause1  = `SC_NONE;
    assign ev_fu      = {ex_v & (ex_cnt == 1) & (ex_u[`U_FU] == `FU_MEM), ex_v & (ex_cnt == 1) & is_fp,
                         3'b0, ex_v & (ex_cnt == 1) & (is_mul | (ex_u[`U_FU] == `FU_ALU))};
    assign ev_branch  = ex_done & (ex_u[`U_BR] | ex_u[`U_JALR]);
    assign ev_mispred = redirect;
    assign ev_dep     = 3'b0;
endmodule
