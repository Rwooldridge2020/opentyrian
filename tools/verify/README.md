# Standalone verification

Run from the repository root with Node 24 and GCC 14. No SDL or npm install is needed.

    node --test tools/verify/test.mts

For five extra checks set DEMO_DIR to a private directory containing demo.1 through demo.5 outside the checkout. Keep recordings and extracted data out of Git. Expected hashes were computed independently by expanding the big-endian waits in Python. Each digest covers only the decoded input bytes. These checks do not exercise game state or display output.

The C test compiles the current src/mtrand.c with C11 and -O2. Review changes to that reference separately. Node executes TypeScript without static type checking.

For future traces call compare with two iterables of flat integer records starting at tick zero. Include keys, cumulative calls and stable named state fields. Sample after the same update in each runtime. The comparison throws on the first mismatch. Verify recording completeness separately since two equally short traces can agree.

Call elapsedClock().reset() on the retained clock before resuming after a hidden interval. Do not sample while hidden. The 250 ms cap applies only to foreground stalls.
