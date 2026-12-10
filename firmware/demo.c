#include <stdint.h>

#define MMIO(offset) (*(volatile uint32_t *)(0x40000000u + (offset)))
enum {
    LED = 0x00, KEYS = 0x04, TICKS = 0x08,
    UART_DATA = 0x0c, UART_STATUS = 0x10, UART_DIV = 0x14,
    TX_READY = 1, RX_VALID = 2, RX_IDLE = 4
};

static void put(char c)
{
    while ((MMIO(UART_STATUS) & TX_READY) == 0) {}
    MMIO(UART_DATA) = (uint32_t)c;
}

static void report(unsigned lamp, unsigned speed, unsigned baud, uint32_t count)
{
    put('L');
    put((char)('0' + lamp));
    put(' ');
    put('F');
    put((char)('0' + speed));
    put(' ');
    put('B');
    put((char)('0' + baud));
    put(' ');
    put('N');
    for (unsigned shift = 32; shift != 0;) {
        shift -= 4;
        unsigned digit = (count >> shift) & 15u;
        put((char)(digit < 10 ? '0' + digit : 'A' + digit - 10));
    }
    put('\r');
    put('\n');
}

static unsigned uart_divisor(unsigned baud)
{
    if (baud == 0) return 5208;
    if (baud == 1) return 2604;
    if (baud == 2) return 1302;
    if (baud == 3) return 868;
    return 434;
}

int main(void)
{
    unsigned speed = 2, baud = 4, requested_baud = 4;
    unsigned lamp = 1;
    uint32_t count = 0;
    uint32_t deadline = MMIO(TICKS) + (100000000u >> speed);
    MMIO(LED) = 1;
    report(lamp, speed, baud, count);

    for (;;) {
        unsigned previous_speed = speed;
        unsigned keys = MMIO(KEYS);
        if (keys) {
            MMIO(KEYS) = keys;
            if (keys & 1u)
                speed = (speed + 1u) & 3u;
            if (keys & 2u)
                requested_baud = (requested_baud == 4 ? 0 : requested_baud + 1);
        }
        if (MMIO(UART_STATUS) & RX_VALID) {
            unsigned c = MMIO(UART_DATA);
            if (c >= 'a' && c <= 'd')
                speed = c - 'a';
            if (c >= '0' && c <= '4')
                requested_baud = c - '0';
        }
        if (speed != previous_speed)
            deadline = MMIO(TICKS) + (100000000u >> speed);
        if (requested_baud != baud &&
            (MMIO(UART_STATUS) & (TX_READY | RX_IDLE)) == (TX_READY | RX_IDLE)) {
            MMIO(UART_DIV) = uart_divisor(requested_baud);
            baud = requested_baud;
        }
        if ((int32_t)(MMIO(TICKS) - deadline) >= 0) {
            deadline += 100000000u >> speed;
            lamp = lamp == 4 ? 1 : lamp << 1;
            MMIO(LED) = lamp;
            report(lamp, speed, baud, ++count);
        }
    }
}
