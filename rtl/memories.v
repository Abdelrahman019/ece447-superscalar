// ---------------------------------------------------------------------------
// memories.v : behavioural instruction and data memories (word addressed)
// ---------------------------------------------------------------------------
module imem #(parameter AW = 12) (
    input  wire [31:0] addr0, addr1,
    output wire [31:0] data0, data1
);
    reg [31:0] mem [0:(1<<AW)-1];
    assign data0 = mem[addr0[AW+1:2]];
    assign data1 = mem[addr1[AW+1:2]];
endmodule

module dmem #(parameter AW = 12) (
    input  wire        clk,
    input  wire [31:0] raddr,
    output wire [31:0] rdata,
    input  wire        we,
    input  wire [31:0] waddr, wdata
);
    reg [31:0] mem [0:(1<<AW)-1];
    assign rdata = mem[raddr[AW+1:2]];
    always @(posedge clk) if (we) mem[waddr[AW+1:2]] <= wdata;
endmodule
