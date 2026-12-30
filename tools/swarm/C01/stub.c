// SPDX-License-Identifier: GPL-2.0-or-later
// STUB EVIDENCE. This is not the game. It copies the control flow of the
// JE_main level loop around the three trace hooks and fakes everything else.
//
//   stub pause   update 0; update 1 with a pause overlay
//                2 updates, 3 presentations
//   stub help    update 0 leaves through in-game help; update 1 inherits
//                skipStarShowVGA, so only the help screen is presented
//                2 updates, 1 presentation
//
// -DHOOK_AT_PRESENT is the negative control: it samples presentations instead.
#include "tick_trace.h"

#include <stdbool.h>
#include <stdio.h>
#include <string.h>

#ifdef HOOK_AT_PRESENT
#define UPDATE_END(early) ((void)0)
#define PRESENT_END() TRACE_TICK_END(0, updates, 0, 0, 0)
#else
#define UPDATE_END(early) TRACE_TICK_END(early, updates, 0, 0, 0)
#define PRESENT_END() ((void)0)
#endif

static int updates = 0;
static int presentations = 0;

static void present(void)
{
	++presentations;
	PRESENT_END();
}

int main(int argc, char *argv[])
{
	const bool help = argc == 2 && strcmp(argv[1], "help") == 0;
	const bool pause = argc == 2 && strcmp(argv[1], "pause") == 0;
	if (!help && !pause)
		return 2;

	bool skipStarShowVGA = false;

	TRACE_TICKS_BEGIN();

level_loop:
	++updates;  // stands in for events, enemies, shots and player movement

	if (help && updates == 1)
	{
		skipStarShowVGA = false;
		present();  // JE_inGameHelp
		skipStarShowVGA = true;
		if (skipStarShowVGA)
		{
			UPDATE_END(1);
			goto level_loop;
		}
	}

	if (pause && updates == 2)
		present();  // JE_pauseGame

	if (!skipStarShowVGA)
		present();  // present_screen
	skipStarShowVGA = false;

	UPDATE_END(0);

	if (updates < 2)
		goto level_loop;

	fprintf(stderr, "updates=%d presentations=%d\n", updates, presentations);
	return 0;
}
