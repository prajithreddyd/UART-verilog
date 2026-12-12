`timescale 1ns/1ps
// Self-checking loopback testbench: uart_tx.tx --> uart_rx.rx
// Scoreboard: every byte sent is pushed to expected[]; the monitor checks each received byte in order.
module tb_uart_loopback;
    parameter CLKS_PER_BIT = 16;          // small for fast sim; use 868 for 100 MHz / 115200 baud
    localparam CLK_PERIOD  = 10;          // 100 MHz
    localparam BIT_TIME    = CLKS_PER_BIT * CLK_PERIOD;

    reg        clk = 0, rst_n = 0;
    reg        tx_start = 0;
    reg  [7:0] tx_data  = 0;
    wire       tx_line, tx_busy, tx_done;
    wire [7:0] rx_data;
    wire       rx_valid, frame_err;

    // Loopback mux: normally TX drives RX; inject_en lets the TB drive the line (for error test)
    reg  inject_en = 0, inject_val = 1;
    wire rx_line = inject_en ? inject_val : tx_line;

    uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
        .clk(clk), .rst_n(rst_n), .tx_start(tx_start), .tx_data(tx_data),
        .tx(tx_line), .tx_busy(tx_busy), .tx_done(tx_done));

    uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
        .clk(clk), .rst_n(rst_n), .rx(rx_line),
        .rx_data(rx_data), .rx_valid(rx_valid), .frame_err(frame_err));

    always #(CLK_PERIOD/2) clk = ~clk;

    // ---------------- Scoreboard ----------------
    reg [7:0] expected [0:4095];
    integer wr_ptr = 0, rd_ptr = 0;
    integer pass_cnt = 0, fail_cnt = 0, ferr_cnt = 0;

    always @(posedge clk) begin
        if (rx_valid) begin
            if (frame_err) begin
                ferr_cnt = ferr_cnt + 1;
            end else if (rd_ptr >= wr_ptr) begin
                $display("[%0t] FAIL: unexpected byte 0x%02h received", $time, rx_data);
                fail_cnt = fail_cnt + 1;
            end else if (rx_data === expected[rd_ptr]) begin
                pass_cnt = pass_cnt + 1;
                rd_ptr   = rd_ptr + 1;
            end else begin
                $display("[%0t] FAIL: expected 0x%02h, got 0x%02h", $time, expected[rd_ptr], rx_data);
                fail_cnt = fail_cnt + 1;
                rd_ptr   = rd_ptr + 1;
            end
        end
    end

    // ---------------- Driver tasks ----------------
    task send_byte(input [7:0] d);
        begin
            while (tx_busy) @(posedge clk);
            @(posedge clk);
            tx_data  <= d;
            tx_start <= 1'b1;
            expected[wr_ptr] = d;
            wr_ptr = wr_ptr + 1;
            @(posedge clk);
            tx_start <= 1'b0;
            @(posedge clk);                 // let tx_busy rise before returning
        end
    endtask

    task wait_idle(input integer extra_bits);
        begin
            while (tx_busy) @(posedge clk);
            repeat (extra_bits * CLKS_PER_BIT + 4) @(posedge clk);
        end
    endtask

    // Drive a raw frame onto the RX line (optionally with a bad stop bit)
    task inject_frame(input [7:0] d, input stop_bit);
        integer i;
        begin
            inject_en = 1; inject_val = 1; #(BIT_TIME);
            inject_val = 0; #(BIT_TIME);                       // start
            for (i = 0; i < 8; i = i + 1) begin
                inject_val = d[i]; #(BIT_TIME);
            end
            inject_val = stop_bit; #(BIT_TIME);                // stop
            inject_val = 1; #(BIT_TIME);
            inject_en = 0;
        end
    endtask

    // ---------------- Test sequence ----------------
    integer i, gap;
    initial begin
        $dumpfile("uart_loopback.vcd");
        $dumpvars(0, tb_uart_loopback);

        repeat (5) @(posedge clk);
        rst_n = 1;
        repeat (5) @(posedge clk);

        // Test 1: directed corner patterns
        $display("Test 1: directed patterns");
        send_byte(8'h00); send_byte(8'hFF); send_byte(8'h55);
        send_byte(8'hAA); send_byte(8'hA5); send_byte(8'h01); send_byte(8'h80);
        wait_idle(2);

        // Test 2: all 256 values, back-to-back (no idle gap)
        $display("Test 2: all 256 values, back-to-back");
        for (i = 0; i < 256; i = i + 1) send_byte(i[7:0]);
        wait_idle(2);

        // Test 3: random data with random idle gaps
        $display("Test 3: 300 random bytes, random gaps");
        for (i = 0; i < 300; i = i + 1) begin
            send_byte($random);
            gap = $urandom_range(0, 20);
            repeat (gap) @(posedge clk);
        end
        wait_idle(2);

        // Test 4: framing error (stop bit = 0), then confirm RX recovers
        $display("Test 4: framing error injection + recovery");
        inject_frame(8'h3C, 1'b0);
        repeat (2 * CLKS_PER_BIT) @(posedge clk);
        send_byte(8'hC3);
        wait_idle(2);

        // Test 5: glitch (short low pulse) must be rejected as a false start
        $display("Test 5: glitch rejection");
        inject_en = 1; inject_val = 1; #(BIT_TIME);
        inject_val = 0; #(BIT_TIME/4); inject_val = 1; #(BIT_TIME*12);
        inject_en = 0;
        send_byte(8'h5A);
        wait_idle(2);

        // ---------------- Report ----------------
        $display("------------------------------------------");
        $display("Bytes sent     : %0d", wr_ptr);
        $display("Bytes matched  : %0d", pass_cnt);
        $display("Mismatches     : %0d", fail_cnt);
        $display("Framing errors : %0d (expected 1)", ferr_cnt);
        if (fail_cnt == 0 && pass_cnt == wr_ptr && ferr_cnt == 1)
            $display("RESULT: PASS");
        else
            $display("RESULT: FAIL");
        $display("------------------------------------------");
        $finish;
    end

    // Watchdog
    initial begin
        #(BIT_TIME * 20 * 800);
        $display("RESULT: FAIL (timeout)");
        $finish;
    end
endmodule
