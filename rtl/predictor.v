// ---------------------------------------------------------------------------
// predictor.v : static prediction on a raw instruction word (pre-decode)
//   BTFN = 1 : backward taken, forward not taken.   BTFN = 0 : never taken.
//   JAL is always followed. JALR is left to the execute stage.
// ---------------------------------------------------------------------------
module predictor #(parameter BTFN = 1) (
    input  wire [31:0] instr, pc,
    output wire        taken,
    output wire [31:0] target
);
    wire is_br  = (instr[6:0] == 7'b1100011);
    wire is_jal = (instr[6:0] == 7'b1101111);
    wire [31:0] imm_b = {{19{instr[31]}}, instr[31], instr[7], instr[30:25], instr[11:8], 1'b0};
    wire [31:0] imm_j = {{11{instr[31]}}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};
    assign taken  = is_jal | (is_br & instr[31] & (BTFN != 0));
    assign target = pc + (is_jal ? imm_j : imm_b);
endmodule
