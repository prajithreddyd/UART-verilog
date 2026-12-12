// UART receiver: 8N1, mid-bit sampling, 2-FF input synchronizer.
module uart_rx #(
    parameter CLKS_PER_BIT = 16
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       rx,
    output reg  [7:0] rx_data,
    output reg        rx_valid,    // 1-cycle pulse: rx_data is valid
    output reg        frame_err    // 1-cycle pulse (with rx_valid): stop bit was 0
);
    localparam [2:0] IDLE = 3'd0, START = 3'd1, DATA = 3'd2, STOP = 3'd3, WAIT_HIGH = 3'd4;

    // Synchronizer (rx is asynchronous to clk)
    reg rx_ff1, rx_ff2;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin rx_ff1 <= 1'b1; rx_ff2 <= 1'b1; end
        else        begin rx_ff1 <= rx;   rx_ff2 <= rx_ff1; end
    end
    wire rx_s = rx_ff2;

    reg [2:0]                       state;
    reg [$clog2(CLKS_PER_BIT)-1:0]  clk_cnt;
    reg [2:0]                       bit_idx;
    reg [7:0]                       shreg;

    wire bit_tick = (clk_cnt == CLKS_PER_BIT - 1);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= IDLE; clk_cnt <= 0; bit_idx <= 0; shreg <= 8'd0;
            rx_data <= 8'd0; rx_valid <= 1'b0; frame_err <= 1'b0;
        end else begin
            rx_valid  <= 1'b0;
            frame_err <= 1'b0;
            case (state)
                IDLE: begin
                    clk_cnt <= 0;
                    bit_idx <= 0;
                    if (!rx_s) state <= START;           // falling edge = possible start bit
                end
                START: begin                              // wait to the middle of the start bit
                    if (clk_cnt == (CLKS_PER_BIT - 1) / 2) begin
                        clk_cnt <= 0;
                        if (!rx_s) state <= DATA;         // still low: genuine start bit
                        else       state <= IDLE;         // glitch: reject
                    end else clk_cnt <= clk_cnt + 1'b1;
                end
                DATA: begin                               // sample every bit period (mid-bit)
                    if (bit_tick) begin
                        clk_cnt <= 0;
                        shreg   <= {rx_s, shreg[7:1]};    // LSB first
                        if (bit_idx == 3'd7) state <= STOP;
                        else bit_idx <= bit_idx + 1'b1;
                    end else clk_cnt <= clk_cnt + 1'b1;
                end
                STOP: begin
                    if (bit_tick) begin
                        clk_cnt   <= 0;
                        rx_data   <= shreg;
                        rx_valid  <= 1'b1;
                        frame_err <= ~rx_s;               // stop bit must be 1
                        state     <= rx_s ? IDLE : WAIT_HIGH;
                    end else clk_cnt <= clk_cnt + 1'b1;
                end
                WAIT_HIGH: if (rx_s) state <= IDLE;       // resync after a framing error
                default:   state <= IDLE;
            endcase
        end
    end
endmodule
