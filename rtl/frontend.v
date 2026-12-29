// ---------------------------------------------------------------------------
// frontend.v : 2-wide fetch + 2-wide decode + 8-entry decoded-instruction queue
//   Shared by the in-order (policies A, B) and out-of-order (policy C) cores.
//   F: read two consecutive words, predict, choose next PC
//   D: decode both words, append to the queue
//   The back end looks at the two oldest queue entries and pops 0, 1 or 2.
// ---------------------------------------------------------------------------
`include "defines.vh"
module frontend #(parameter BTFN = 1) (
    input  wire           clk, rst,
    output wire [31:0]    iaddr0, iaddr1,
    input  wire [31:0]    idata0, idata1,
    input  wire           redirect,
    input  wire [31:0]    redirect_pc,
    input  wire [1:0]     pop,
    output wire           v0, v1,
    output wire [`UW-1:0] u0, u1,
    output reg            recovering      // 1 from a redirect until the queue refills
);
    // ---- Fetch --------------------------------------------------------------
    reg  [31:0] pc;
    wire        t0, t1;
    wire [31:0] tgt0, tgt1;
    assign iaddr0 = pc;
    assign iaddr1 = pc + 32'd4;
    predictor #(.BTFN(BTFN)) p0 (.instr(idata0), .pc(iaddr0), .taken(t0), .target(tgt0));
    predictor #(.BTFN(BTFN)) p1 (.instr(idata1), .pc(iaddr1), .taken(t1), .target(tgt1));

    reg         fd_v0, fd_v1, fd_t0, fd_t1;
    reg  [31:0] fd_i0, fd_i1, fd_pc;

    // ---- Decode -------------------------------------------------------------
    wire [`UW-1:0] d0, d1;
    decoder dec0 (.instr(fd_i0), .pc(fd_pc),         .ptaken(fd_t0), .uop(d0));
    decoder dec1 (.instr(fd_i1), .pc(fd_pc + 32'd4), .ptaken(fd_t1), .uop(d1));

    // ---- Queue ----------------------------------------------------------------
    reg [`UW-1:0] q [0:7];
    reg [2:0] head, tail;
    reg [3:0] count;
    assign v0 = (count >= 4'd1);
    assign v1 = (count >= 4'd2);
    assign u0 = q[head];
    assign u1 = q[head + 3'd1];

    wire       room = (count <= 4'd6);
    wire [1:0] push = room ? ({1'b0, fd_v0} + {1'b0, fd_v1}) : 2'd0;

    always @(posedge clk) begin
        if (rst) begin
            pc <= 0; fd_v0 <= 0; fd_v1 <= 0; head <= 0; tail <= 0; count <= 0; recovering <= 0;
        end else if (redirect) begin
            pc <= redirect_pc; fd_v0 <= 0; fd_v1 <= 0; head <= 0; tail <= 0; count <= 0;
            recovering <= 1;
        end else begin
            if (room) begin
                fd_v0 <= 1;      fd_i0 <= idata0; fd_t0 <= t0;
                fd_v1 <= ~t0;    fd_i1 <= idata1; fd_t1 <= t1;   // slot 1 is off-path if slot 0 jumps
                fd_pc <= pc;
                pc    <= t0 ? tgt0 : (t1 ? tgt1 : pc + 32'd8);
            end
            if (push != 0) begin
                q[tail] <= d0;                                   // fd_v0 is set whenever fd_v1 is
                if (push == 2'd2) q[tail + 3'd1] <= d1;
                recovering <= 0;
            end
            tail  <= tail + {1'b0, push};
            head  <= head + {1'b0, pop};
            count <= count + {2'b0, push} - {2'b0, pop};
        end
    end
endmodule
