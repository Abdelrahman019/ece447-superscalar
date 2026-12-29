// ---------------------------------------------------------------------------
// defines.vh : shared encodings for the ECE447 superscalar project
// ---------------------------------------------------------------------------
`ifndef DEFINES_VH
`define DEFINES_VH

// Functional-unit classes
`define FU_ALU 3'd0
`define FU_MUL 3'd1      // multiplier hangs off the ALU0 issue port
`define FU_FP  3'd2
`define FU_MEM 3'd3
`define FU_NONE 3'd4     // HALT only

// Result latency of each class (issue -> value on bypass bus), in cycles
`define LAT_ALU 3'd1
`define LAT_MEM 3'd2
`define LAT_MUL 3'd3
`define LAT_FP  3'd4

// ALU operations
`define ALU_ADD 4'd0
`define ALU_SUB 4'd1
`define ALU_SLL 4'd2
`define ALU_SLT 4'd3
`define ALU_SLTU 4'd4
`define ALU_XOR 4'd5
`define ALU_SRL 4'd6
`define ALU_SRA 4'd7
`define ALU_OR  4'd8
`define ALU_AND 4'd9
`define ALU_PASSB 4'd10  // LUI

// Decoded micro-op ("uop") bus: field positions
`define UW 104
`define U_FU     2:0
`define U_ALUOP  6:3
`define U_USEIMM 7
`define U_BR     8       // conditional branch
`define U_JAL    9
`define U_JALR   10
`define U_F3     13:11
`define U_LOAD   14
`define U_STORE  15
`define U_FPMUL  16
`define U_HALT   17
`define U_RD     23:18   // logical register: 0-31 = x0-x31, 32-47 = f0-f15
`define U_RS1    29:24
`define U_RS2    35:30
`define U_WEN    36
`define U_USE1   37
`define U_USE2   38
`define U_IMM    70:39
`define U_PTAKEN 71      // predicted taken at fetch
`define U_PC     103:72

// Stall-cause codes reported to the testbench counters
`define SC_NONE   3'd0
`define SC_RAW    3'd1   // true data dependency
`define SC_FALSE  3'd2   // WAW / WAR dependency
`define SC_RES    3'd3   // functional-unit (structural) conflict
`define SC_ORDER  3'd4   // completion order (policy A) or load waiting on store
`define SC_BRANCH 3'd5   // refilling after a misprediction
`define SC_EMPTY  3'd6   // front end has nothing to offer (start-up, drain)
`endif
