// UART transmitter: 8N1 (1 start bit, 8 data bits LSB first, no parity, 1 stop bit)
// CLKS_PER_BIT = clk_freq / baud_rate (e.g. 100 MHz / 115200 = 868)
module uart_tx #(
    parameter CLKS_PER_BIT = 16
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tx_start,   // 1-cycle pulse to begin sending tx_data
    input  wire [7:0] tx_data,
    output reg        tx,         // serial line (idle high)
    output wire       tx_busy,
    output reg        tx_done     // 1-cycle pulse when the stop bit finishes
);
    localparam [1:0] IDLE = 2'd0, START = 2'd1, DATA = 2'd2, STOP = 2'd3;

    reg [1:0]                       state;
    reg [$clog2(CLKS_PER_BIT)-1:0]  clk_cnt;
    reg [2:0]                       bit_idx;
    reg [7:0]                       shreg;

    assign tx_busy = (state != IDLE);

    wire bit_tick = (clk_cnt == CLKS_PER_BIT - 1);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state   <= IDLE;
            tx      <= 1'b1;
            clk_cnt <= 0;
            bit_idx <= 0;
            shreg   <= 8'd0;
            tx_done <= 1'b0;
        end else begin
            tx_done <= 1'b0;
            case (state)
                IDLE: begin
                    tx      <= 1'b1;
                    clk_cnt <= 0;
                    bit_idx <= 0;
                    if (tx_start) begin
                        shreg <= tx_data;   // latch data
                        state <= START;
                    end
                end
                START: begin
                    tx <= 1'b0;
                    if (bit_tick) begin clk_cnt <= 0; state <= DATA; end
                    else clk_cnt <= clk_cnt + 1'b1;
                end
                DATA: begin
                    tx <= shreg[0];
                    if (bit_tick) begin
                        clk_cnt <= 0;
                        shreg   <= {1'b0, shreg[7:1]};
                        if (bit_idx == 3'd7) state <= STOP;
                        else bit_idx <= bit_idx + 1'b1;
                    end else clk_cnt <= clk_cnt + 1'b1;
                end
                STOP: begin
                    tx <= 1'b1;
                    if (bit_tick) begin
                        clk_cnt <= 0;
                        state   <= IDLE;
                        tx_done <= 1'b1;
                    end else clk_cnt <= clk_cnt + 1'b1;
                end
            endcase
        end
    end
endmodule
