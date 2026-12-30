// SPDX-License-Identifier: GPL-2.0-or-later
#include "mtrand.h"
#include <stdio.h>

int main(void)
{
    const unsigned long seeds[] = {32402394UL, 0UL, 0xffffffffUL};
    for (size_t i = 0; i < sizeof seeds / sizeof seeds[0]; i++) {
        MtState state;
        mt_srand_r(&state, seeds[i]);
        for (int j = 0; j < 10000; j++)
            printf("%lu\n", mt_rand_r(&state));
    }
    return 0;
}
