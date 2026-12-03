`timescale 1ns / 1ps

module icg_cell (
    input  wire clk,
    input  wire en,
    input  wire scan_en,
    output wire gclk
);
    /* verilator lint_off LATCH */ reg en_latch;

    always @(*) begin
        if (!clk)
            en_latch = en | scan_en;
    end

    assign gclk = clk & en_latch;

endmodule
