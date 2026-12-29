// ---------------------------------------------------------------------------
// alu.v : single-cycle integer ALU with branch resolution
// ---------------------------------------------------------------------------
`include "defines.vh"
module alu (
    input  wire [`UW-1:0] uop,
    input  wire [31:0]    a,
    input  wire [31:0]    b,
    output reg  [31:0]    y,
    output wire           mispredict,   // qualified by the unit's valid bit outside
    output wire [31:0]    redirect_pc
);
    wire [31:0] pc  = uop[`U_PC];
    wire [31:0] imm = uop[`U_IMM];
    wire [31:0] bb  = uop[`U_USEIMM] ? imm : b;
    wire [31:0] pc4 = pc + 32'd4;
    reg taken;

    always @* begin
        case (uop[`U_ALUOP])
            `ALU_ADD:  y = a + bb;
            `ALU_SUB:  y = a - bb;
            `ALU_SLL:  y = a << bb[4:0];
            `ALU_SLT:  y = {31'b0, $signed(a) < $signed(bb)};
            `ALU_SLTU: y = {31'b0, a < bb};
            `ALU_XOR:  y = a ^ bb;
            `ALU_SRL:  y = a >> bb[4:0];
            `ALU_SRA:  y = $signed(a) >>> bb[4:0];
            `ALU_OR:   y = a | bb;
            `ALU_AND:  y = a & bb;
            default:   y = bb;
        endcase
        if (uop[`U_JAL] || uop[`U_JALR]) y = pc4;   // link value

        case (uop[`U_F3])
            3'b000:  taken = (a == b);
            3'b001:  taken = (a != b);
            3'b100:  taken = ($signed(a) <  $signed(b));
            3'b101:  taken = ($signed(a) >= $signed(b));
            3'b110:  taken = (a <  b);
            3'b111:  taken = (a >= b);
            default: taken = 1'b0;
        endcase
    end

    // JAL targets are always right at fetch; JALR is never predicted.
    assign mispredict  = uop[`U_JALR] | (uop[`U_BR] & (taken != uop[`U_PTAKEN]));
    assign redirect_pc = uop[`U_JALR] ? ((a + imm) & 32'hFFFF_FFFE)
                                      : (taken ? pc + imm : pc4);
endmodule
