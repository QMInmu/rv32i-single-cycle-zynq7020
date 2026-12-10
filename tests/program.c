#include <stdint.h>

static void sort(int *values, unsigned length)
{
    for (unsigned i = 1; i < length; i++) {
        int value = values[i];
        unsigned j = i;
        while (j && values[j - 1] > value) {
            values[j] = values[j - 1];
            j--;
        }
        values[j] = value;
    }
}

__attribute__((noinline))
static unsigned recursive_sum(unsigned value)
{
    if (!value)
        return 0;
    return value + recursive_sum(value - 1);
}

static unsigned uppercase(char *str)
{
    unsigned changed = 0;
    for (; *str; str++) {
        if (*str >= 'a' && *str <= 'z') {
            *str = (char)(*str - ('a' - 'A'));
            changed++;
        }
    }
    return changed;
}

unsigned test_program(void)
{
    int values[5];
    char str[4];
    volatile int seed = 7;
    values[0] = seed;
    values[1] = -seed;
    values[2] = seed + 2;
    values[3] = seed;
    values[4] = seed - 7;
    sort(values, 5);
    if (values[0] != -7 || values[1] != 0 || values[2] != 7 || values[3] != 7 || values[4] != 9)
        return 3;
    if (recursive_sum((unsigned)values[2]) != 28)
        return 5;
    str[0] = (char)('a' + values[1]);
    str[1] = '0';
    str[2] = (char)('a' + values[4]);
    str[3] = 0;
    if (uppercase(str) != 2 || str[0] != 'A' || str[1] != '0' || str[2] != 'J')
        return 7;
    return 1;
}
