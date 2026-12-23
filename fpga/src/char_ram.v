module char_ram(
    input  wire        clka,
    input  wire        wea,
    input  wire [10:0] addra,
    input  wire [7:0]  dina,
    input  wire        clkb,
    input  wire [10:0] addrb,
    output reg  [7:0]  doutb
);
    reg [7:0] mem [0:2047];
    always @(posedge clka) begin
        if (wea)
            mem[addra] <= dina;
    end
    always @(posedge clkb) begin
        doutb <= mem[addrb];
    end
endmodule
