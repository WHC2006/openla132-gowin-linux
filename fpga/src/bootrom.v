module bootrom(
    input  wire        clk,
    input  wire        ce,
    input  wire [10:0] addr,
    output reg  [31:0] rdata
);
    reg [31:0] mem [0:2047];
    initial begin
        $readmemh("fw/bootrom.hex", mem);
    end
    always @(posedge clk) begin
        if (ce)
            rdata <= mem[addr];
    end
endmodule
