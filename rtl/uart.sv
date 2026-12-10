`timescale 1ns/1ps

module uart (
    input  logic        clk,
    input  logic        reset,
    input  logic        rx,
    output logic        tx,
    input  logic [15:0] divisor,
    input  logic        tx_write,
    input  logic [7:0]  tx_data,
    output logic        tx_ready,
    input  logic        rx_read,
    output logic [7:0]  rx_data,
    output logic        rx_valid,
    output logic        rx_idle
);
    logic [9:0] tx_shift;
    logic [3:0] tx_left;
    logic [15:0] tx_timer, rx_timer;
    (* ASYNC_REG = "TRUE" *) logic [1:0] rx_sync;
    typedef enum logic [1:0] {IDLE, START, DATA, STOP} rx_state_t;
    rx_state_t state;
    logic [7:0] rx_shift;
    logic [2:0] rx_bit;

    assign tx_ready = tx_left == 0;
    assign tx = tx_ready ? 1'b1 : tx_shift[0];
    assign rx_idle = state == IDLE && rx_sync[1];

    always_ff @(posedge clk) begin
        if (reset) begin
            tx_shift <= '1;
            tx_left <= 0;
            tx_timer <= 0;
        end else if (tx_ready) begin
            if (tx_write) begin
                tx_shift <= {1'b1, tx_data, 1'b0};
                tx_left <= 10;
                tx_timer <= divisor - 16'd1;
            end
        end else if (tx_timer == 0) begin
            tx_shift <= {1'b1, tx_shift[9:1]};
            tx_left <= tx_left - 1'b1;
            tx_timer <= divisor - 16'd1;
        end else begin
            tx_timer <= tx_timer - 1'b1;
        end
    end

    always_ff @(posedge clk) begin
        if (reset) begin
            rx_sync <= '1;
            state <= IDLE;
            rx_timer <= 0;
            rx_shift <= 0;
            rx_bit <= 0;
            rx_valid <= 0;
            rx_data <= 0;
        end else begin
            rx_sync <= {rx_sync[0], rx};
            if (rx_read)
                rx_valid <= 0;
            if (state == IDLE) begin
                if (!rx_sync[1]) begin
                    state <= START;
                    rx_timer <= (divisor >> 1) - 16'd1;
                end
            end else if (rx_timer != 0) begin
                rx_timer <= rx_timer - 1'b1;
            end else begin
                rx_timer <= divisor - 16'd1;
                case (state)
                    START: begin
                        state <= rx_sync[1] ? IDLE : DATA;
                        rx_bit <= 0;
                    end
                    DATA: begin
                        rx_shift <= {rx_sync[1], rx_shift[7:1]};
                        rx_bit <= rx_bit + 1'b1;
                        if (rx_bit == 7)
                            state <= STOP;
                    end
                    STOP: begin
                        if (rx_sync[1] && (!rx_valid || rx_read)) begin
                            rx_data <= rx_shift;
                            rx_valid <= 1;
                        end
                        state <= IDLE;
                    end
                    default: state <= IDLE;
                endcase
            end
        end
    end
endmodule
