// ---------------------------------------------------------------------------
// decoder.v : combinational decoder, RV32I/M/F subset -> uop bus
// Unsupported encodings decode to a NOP (no destination, no side effects).
// ---------------------------------------------------------------------------
`include "defines.vh"
module decoder (
    input  wire [31:0]    instr,
    input  wire [31:0]    pc,
    input  wire           ptaken,
    output reg  [`UW-1:0] uop
);
    wire [6:0] opc = instr[6:0];
    wire [2:0] f3  = instr[14:12];
    wire [6:0] f7  = instr[31:25];
    wire [5:0] xrd = {1'b0, instr[11:7]},  xrs1 = {1'b0, instr[19:15]}, xrs2 = {1'b0, instr[24:20]};
    wire [5:0] frd = {2'b10, instr[10:7]}, frs1 = {2'b10, instr[18:15]}, frs2 = {2'b10, instr[23:20]};
    wire [31:0] imm_i = {{20{instr[31]}}, instr[31:20]};
    wire [31:0] imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    wire [31:0] imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
    wire [31:0] imm_u = {instr[31:12], 12'b0};
    wire [31:0] imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

    reg [3:0] aop;
    always @* begin
        case (f3)
            3'b000: aop = (opc[5] && f7[5]) ? `ALU_SUB : `ALU_ADD;
            3'b001: aop = `ALU_SLL;
            3'b010: aop = `ALU_SLT;
            3'b011: aop = `ALU_SLTU;
            3'b100: aop = `ALU_XOR;
            3'b101: aop = f7[5] ? `ALU_SRA : `ALU_SRL;
            3'b110: aop = `ALU_OR;
            default: aop = `ALU_AND;
        endcase
    end

    always @* begin
        uop = {`UW{1'b0}};
        uop[`U_PC]     = pc;
        uop[`U_PTAKEN] = ptaken;
        uop[`U_F3]     = f3;
        uop[`U_FU]     = `FU_ALU;
        case (opc)
            7'b0110011: begin                                   // OP / MUL
                uop[`U_RD] = xrd; uop[`U_RS1] = xrs1; uop[`U_RS2] = xrs2;
                uop[`U_WEN] = 1; uop[`U_USE1] = 1; uop[`U_USE2] = 1;
                if (f7 == 7'b0000001) uop[`U_FU] = `FU_MUL;
                else                  uop[`U_ALUOP] = aop;
            end
            7'b0010011: begin                                   // OP-IMM
                uop[`U_RD] = xrd; uop[`U_RS1] = xrs1;
                uop[`U_WEN] = 1; uop[`U_USE1] = 1;
                uop[`U_USEIMM] = 1; uop[`U_IMM] = imm_i; uop[`U_ALUOP] = aop;
            end
            7'b0110111: begin                                   // LUI
                uop[`U_RD] = xrd; uop[`U_WEN] = 1;
                uop[`U_USEIMM] = 1; uop[`U_IMM] = imm_u; uop[`U_ALUOP] = `ALU_PASSB;
            end
            7'b0000011, 7'b0000111: begin                       // LW, FLW
                uop[`U_FU] = `FU_MEM; uop[`U_LOAD] = 1;
                uop[`U_RD] = opc[2] ? frd : xrd; uop[`U_RS1] = xrs1;
                uop[`U_WEN] = 1; uop[`U_USE1] = 1; uop[`U_IMM] = imm_i;
            end
            7'b0100011, 7'b0100111: begin                       // SW, FSW
                uop[`U_FU] = `FU_MEM; uop[`U_STORE] = 1;
                uop[`U_RS1] = xrs1; uop[`U_RS2] = opc[2] ? frs2 : xrs2;
                uop[`U_USE1] = 1; uop[`U_USE2] = 1; uop[`U_IMM] = imm_s;
            end
            7'b1010011: if (f7 == 7'b0000000 || f7 == 7'b0001000) begin // FADD.S, FMUL.S
                uop[`U_FU] = `FU_FP; uop[`U_FPMUL] = f7[3];
                uop[`U_RD] = frd; uop[`U_RS1] = frs1; uop[`U_RS2] = frs2;
                uop[`U_WEN] = 1; uop[`U_USE1] = 1; uop[`U_USE2] = 1;
            end
            7'b1100011: begin                                   // BEQ BNE BLT BGE BLTU BGEU
                uop[`U_BR] = 1; uop[`U_RS1] = xrs1; uop[`U_RS2] = xrs2;
                uop[`U_USE1] = 1; uop[`U_USE2] = 1; uop[`U_IMM] = imm_b;
            end
            7'b1101111: begin                                   // JAL
                uop[`U_JAL] = 1; uop[`U_RD] = xrd; uop[`U_WEN] = 1; uop[`U_IMM] = imm_j;
            end
            7'b1100111: begin                                   // JALR
                uop[`U_JALR] = 1; uop[`U_RD] = xrd; uop[`U_WEN] = 1;
                uop[`U_RS1] = xrs1; uop[`U_USE1] = 1; uop[`U_IMM] = imm_i;
            end
            7'b1110011: begin                                   // EBREAK = HALT
                uop[`U_HALT] = 1; uop[`U_FU] = `FU_NONE;
            end
            default: ;                                          // NOP
        endcase
        if (uop[`U_RD] == 6'd0) uop[`U_WEN] = 0;                // x0 is never written
    end
endmodule
