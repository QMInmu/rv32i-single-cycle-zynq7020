`timescale 1ns/1ps

module board_tb;
    logic clk = 0, reset_n = 0;
    always #10 clk = ~clk;
    logic [1:0] key = '1;
    logic [1:0] led;
    logic core_led, tx;
    wire [2:0] lamps = {core_led, ~led};
    localparam string BOOT_LINE = {"L1 F2 B4 N00000000", 8'h0d, 8'h0a};
    time prev_change;
    logic uart_checked = 0;

    navigator_top #(.TICK_SCALE(64), .DEBOUNCE_CYCLES(6)) dut (
        .sys_clk(clk), .sys_rst_n(reset_n), .key(key), .led(led),
        .core_led(core_led), .uart_rxd(1'b1), .uart_txd(tx)
    );

    task automatic next_mask(input logic [2:0] mask);
        @(lamps);
        if (lamps !== mask)
            $fatal(1, "LED pin mask was %b, expected %b", lamps, mask);
    endtask

    task automatic check_interval(input time target);
        time actual;
        actual = $time - prev_change;
        if (actual < target - 1000 || actual > target + 1000)
            $fatal(1, "LED interval was %0d ns, expected %0d ns", actual, target);
        prev_change = $time;
    endtask

    // Decode the waveform independently of the RTL UART receiver.
    initial begin : check_first_uart_line
        logic [7:0] received;
        wait (reset_n);
        for (integer character = 0; character < BOOT_LINE.len(); character = character + 1) begin
            @(negedge tx);
            repeat (651) @(negedge clk);
            for (integer bit_index = 0; bit_index < 8; bit_index = bit_index + 1) begin
                received[bit_index] = tx;
                repeat (434) @(negedge clk);
            end
            if (tx !== 1'b1 || received !== BOOT_LINE.getc(character))
                $fatal(1, "UART byte %0d: got %h, expected %h", character, received, BOOT_LINE.getc(character));
        end
        uart_checked = 1;
        $display("BOARD_UART_WAVEFORM_PASS");
    end

    initial begin
        repeat (4) @(negedge clk);
        reset_n = 1;
        next_mask(3'b001);
        next_mask(3'b010);
        prev_change = $time;
        next_mask(3'b100);
        check_interval(7_812_500); // 0.5 s at 64x timer scaling
        next_mask(3'b001);
        check_interval(7_812_500);
        repeat (100_000) @(negedge clk);
        key[0] = 0;
        repeat (30) @(negedge clk);
        key[0] = 1;
        next_mask(3'b010);
        prev_change = $time;
        next_mask(3'b100);
        check_interval(3_906_250); // 0.25 s after the key event
        next_mask(3'b001);
        check_interval(3_906_250);
        if (!uart_checked)
            $fatal(1, "UART did not send the expected boot line");
        $display("BOARD_LED_ORDER_AND_KEY_PASS");
        $finish;
    end

    initial begin
        #60_000_000;
        $fatal(1, "board simulation timed out");
    end
endmodule
