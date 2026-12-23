// Small dual-clock asynchronous FIFO (Gray-coded pointers, show-ahead read).
module async_fifo #(
    parameter integer DW = 8,
    parameter integer AW = 4
)(
    input  wire          wclk,
    input  wire          wrst,
    input  wire          winc,
    input  wire [DW-1:0] wdata,
    output wire          wfull,

    input  wire          rclk,
    input  wire          rrst,
    input  wire          rinc,
    output wire [DW-1:0] rdata,
    output wire          rempty
);
    localparam integer DEPTH = (1 << AW);

    reg [DW-1:0] mem [0:DEPTH-1];

    reg [AW:0] wbin, wptr;
    reg [AW:0] rbin, rptr;

    (* async_reg = "true" *) reg [AW:0] rptr_s1, rptr_s2;
    (* async_reg = "true" *) reg [AW:0] wptr_s1, wptr_s2;

    wire [AW:0] wbin_next = wbin + {{AW{1'b0}}, 1'b1};
    wire [AW:0] wptr_next = (wbin_next >> 1) ^ wbin_next;
    wire [AW:0] rbin_next = rbin + {{AW{1'b0}}, 1'b1};
    wire [AW:0] rptr_next = (rbin_next >> 1) ^ rbin_next;

    // Full when write pointer is one wrap ahead of synchronized read pointer.
    assign wfull  = (wptr == {~rptr_s2[AW:AW-1], rptr_s2[AW-2:0]});
    assign rempty = (rptr == wptr_s2);

    wire winc_eff = winc && !wfull;
    wire rinc_eff = rinc && !rempty;

    always @(posedge wclk or posedge wrst) begin
        if (wrst) begin
            wbin <= {(AW+1){1'b0}};
            wptr <= {(AW+1){1'b0}};
        end else if (winc_eff) begin
            wbin <= wbin_next;
            wptr <= wptr_next;
        end
    end

    always @(posedge wclk) begin
        if (winc_eff)
            mem[wbin[AW-1:0]] <= wdata;
    end

    always @(posedge rclk or posedge rrst) begin
        if (rrst) begin
            rbin <= {(AW+1){1'b0}};
            rptr <= {(AW+1){1'b0}};
        end else if (rinc_eff) begin
            rbin <= rbin_next;
            rptr <= rptr_next;
        end
    end

    always @(posedge rclk or posedge rrst) begin
        if (rrst) begin
            wptr_s1 <= {(AW+1){1'b0}};
            wptr_s2 <= {(AW+1){1'b0}};
        end else begin
            wptr_s1 <= wptr;
            wptr_s2 <= wptr_s1;
        end
    end

    always @(posedge wclk or posedge wrst) begin
        if (wrst) begin
            rptr_s1 <= {(AW+1){1'b0}};
            rptr_s2 <= {(AW+1){1'b0}};
        end else begin
            rptr_s1 <= rptr;
            rptr_s2 <= rptr_s1;
        end
    end

    assign rdata = mem[rbin[AW-1:0]];
endmodule
