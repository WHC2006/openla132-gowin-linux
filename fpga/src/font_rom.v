module font_rom(
    input  wire        clk,
    input  wire [11:0] addr,
    output reg  [7:0]  dout
);
    reg [7:0] mem [0:4095];
    initial begin
        $readmemh("fw/font_rom.hex", mem);
    end
    always @(posedge clk) begin
        dout <= mem[addr];
    end
endmodule
