// ACG720 / GW5AT TMDS lane serializer adapter.
// Maps 8-bit parallel data {high[3:0], low[3:0]} onto four double-data-rate
// outputs using Gowin ODDR primitives.  Written for this project; see NOTICE.
module oddr_serializer(
    input  wire       clk,
    input  wire [7:0] din,
    output wire [3:0] q
);
    wire vcc = 1'b1;

    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : g_lane
            ODDR u_oddr (
                .Q0 (q[i]),
                .Q1 (),
                .D0 (din[i]),
                .D1 (din[4 + i]),
                .TX (1'b0),
                .CLK(clk)
            );
        end
    endgenerate

    // Keep the Gowin global set/reset primitive released (GSRI high).
    GSR u_gsr (
        .GSRI(vcc)
    );
endmodule
