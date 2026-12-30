// SPDX-License-Identifier: GPL-2.0-or-later
// LD_PRELOAD helper for demo.sh. Replaces the SDL clock with a virtual one so
// demos run without real waits, and marks each presentation in the output.
#include <stdint.h>
#include <stdio.h>

static uint32_t now, polls;

uint32_t SDL_GetTicks(void)
{
	if (++polls % 64 == 0)  // keep loops that never sleep moving
		++now;
	return now;
}

void SDL_Delay(uint32_t ms) { now += ms ? ms : 1; }

void SDL_RenderPresent(void *renderer)
{
	(void)renderer;
	puts("{\"present\":1}");
}
