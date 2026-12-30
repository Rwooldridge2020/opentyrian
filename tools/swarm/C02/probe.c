// SPDX-License-Identifier: GPL-2.0-or-later
/* Prints draws from the global generator; checks the gated call counter. */
#include "mtrand.h"
#include <stdio.h>

#define DRAWS 10000
#ifndef EXPECT_DRAWS
#define EXPECT_DRAWS DRAWS
#endif

#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL: %s\n", #c); return 1; } } while (0)

int main(void)
{
	static unsigned long first[DRAWS];

	mt_srand(32402394UL);
	for (int i = 0; i < DRAWS; ++i)
		printf("%lu\n", first[i] = mt_rand());
#ifdef SWARM_RNG_COUNT
	CHECK(mt_global_calls == EXPECT_DRAWS);

	/* a private generator never touches the global counter, or resets it */
	static MtState other;
	mt_srand_r(&other, 1UL);
	for (int i = 0; i < 1000; ++i)
		(void)mt_rand_r(&other);
	CHECK(mt_global_calls == DRAWS);

	/* seeding again resets the counter and replays the stream */
	mt_srand(32402394UL);
	CHECK(mt_global_calls == 0);
	for (int i = 0; i < DRAWS; ++i)
		CHECK(mt_rand() == first[i]);
	CHECK(mt_global_calls == DRAWS);

	/* the float helpers draw through the same path */
	(void)mt_rand_1();
	(void)mt_rand_lt1();
	CHECK(mt_global_calls == DRAWS + 2);
	fprintf(stderr, "counter checks passed\n");
#endif
	return 0;
}
