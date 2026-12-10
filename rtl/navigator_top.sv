`timescale 1ns/1ps

module navigator_top #(
    parameter ROM_FILE = "demo.mem",
    parameter integer TICK_SCALE = 1,
    parameter integer DEBOUNCE_CYCLES = 500_000
) (
    input  logic       sys_clk,
    input  logic       sys_rst_n,
    input  logic [1:0] key,
    output logic [1:0] led,
    output logic       core_led,
    input  logic       uart_rxd,
    output logic       uart_txd
);
    (* ASYNC_REG = "TRUE" *) logic [3:0] reset_pipe = 0;
    wire reset = !reset_pipe[3];
    always_ff @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n)
            reset_pipe <= 0;
        else
            reset_pipe <= {reset_pipe[2:0], 1'b1};
    end

    logic [31:0] pc, instruction, address, read_data, write_data;
    logic read_strobe;
    logic [3:0] write_strobe;
    logic [31:0] rom [0:511];
    (* ram_style = "distributed" *) logic [31:0] ram [0:255];
    wire ram_selected = address[31:10] == 22'h4;
    wire mmio_selected = address[31:5] == 27'h2000000;
    wire [2:0] mmio_word = address[4:2];
    wire mmio_write = mmio_selected && write_strobe == 4'b1111;
    wire mmio_read = mmio_selected && read_strobe;
    logic [31:0] ticks;
    logic [2:0] led_on;
    logic [1:0] key_event;
    wire [1:0] key_pressed;
    logic [15:0] divisor;
    logic tx_ready, rx_valid, rx_idle;
    logic [7:0] rx_data;
    wire tx_write = mmio_write && mmio_word == 3;
    wire rx_read = mmio_read && mmio_word == 3;

    initial begin
        $readmemh(ROM_FILE, rom);
        for (integer i = 0; i < 256; i = i + 1)
            ram[i] = 0;
    end

    assign instruction = pc[31:11] == 0 ? rom[pc[10:2]] : 32'h00100073;
    assign led = ~led_on[1:0];
    // The two bottom-board LEDs sink current. The core-board LED sources it.
    assign core_led = led_on[2];

    rv32i_core cpu (
        .clk(sys_clk), .reset(reset), .pc(pc), .instruction(instruction),
        .data_address(address), .data_read(read_strobe), .data_in(read_data),
        .data_out(write_data), .data_strobe(write_strobe),
        .halted(), .halt_cause()
    );

    uart serial (
        .clk(sys_clk), .reset(reset), .rx(uart_rxd), .tx(uart_txd),
        .divisor(divisor), .tx_write(tx_write), .tx_data(write_data[7:0]),
        .tx_ready(tx_ready), .rx_read(rx_read), .rx_data(rx_data),
        .rx_valid(rx_valid), .rx_idle(rx_idle)
    );

    always_comb begin
        read_data = 0;
        if (ram_selected) begin
            read_data = ram[address[9:2]];
        end else if (mmio_selected) begin
            case (mmio_word)
                0: read_data = {29'b0, led_on};
                1: read_data = {30'b0, key_event};
                2: read_data = ticks;
                3: read_data = {24'b0, rx_data};
                4: read_data = {29'b0, rx_idle, rx_valid, tx_ready};
                5: read_data = {16'b0, divisor};
                default: read_data = 0;
            endcase
        end
    end

    always_ff @(posedge sys_clk) begin
        if (ram_selected)
            for (integer lane = 0; lane < 4; lane = lane + 1)
                if (write_strobe[lane])
                    ram[address[9:2]][8*lane +: 8] <= write_data[8*lane +: 8];

        if (reset) begin
            ticks <= 0;
            led_on <= 0;
            key_event <= 0;
            divisor <= 16'd434;
        end else begin
            ticks <= ticks + TICK_SCALE;
            key_event <= (key_event & ~(mmio_write && mmio_word == 1 ?
                           write_data[1:0] : 2'b0)) | key_pressed;
            if (mmio_write && mmio_word == 0)
                led_on <= write_data[2:0];
            if (mmio_write && mmio_word == 5 && tx_ready && rx_idle && write_data[15:0] >= 8)
                divisor <= write_data[15:0];
        end
    end

    for (genvar i = 0; i < 2; i = i + 1) begin : debounced_key
        localparam integer COUNTER_WIDTH = $clog2(DEBOUNCE_CYCLES + 1);
        localparam logic [COUNTER_WIDTH-1:0] DEBOUNCE_LIMIT = COUNTER_WIDTH'(DEBOUNCE_CYCLES - 1);
        (* ASYNC_REG = "TRUE" *) logic [1:0] sampled;
        logic stable;
        logic [COUNTER_WIDTH-1:0] counter;
        logic pressed;
        assign key_pressed[i] = pressed;
        always_ff @(posedge sys_clk) begin
            if (reset) begin
                sampled <= '1;
                stable <= 1;
                counter <= 0;
                pressed <= 0;
            end else begin
                sampled <= {sampled[0], key[i]};
                pressed <= 0;
                if (sampled[1] == stable) begin
                    counter <= 0;
                end else if (counter == DEBOUNCE_LIMIT) begin
                    stable <= sampled[1];
                    counter <= 0;
                    pressed <= !sampled[1];
                end else begin
                    counter <= counter + 1'b1;
                end
            end
        end
    end
endmodule
