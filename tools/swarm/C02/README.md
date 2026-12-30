# C02 · Global random call counter

Base `26e40a2`. `rng-count.patch` adds `mt_global_calls`, compiled only with `-DSWARM_RNG_COUNT`.
It counts `mt_rand_r` calls on `mt_global` and resets when `mt_global` is seeded.

    sh tools/swarm/C02/verify.sh                                      # passes
    PROBE_FLAGS=-DEXPECT_DRAWS=9999 sh tools/swarm/C02/verify.sh      # must fail

Expected and actual (GCC 13.3.0 and Clang 18.1.3, Linux x86_64):
`counter checks passed`, `draws: 10000, identical before / flag off / flag on`,
stream SHA-256 `dfe8de0d38540435e2b9e636c280f60d8492fc1bc64d247dbb930874077c22b4`.
Negative control: `FAIL: mt_global_calls == EXPECT_DRAWS`, exit 1.

Limits: the counter is not part of `MtState`, so copying `mt_global` out and back does not
restore it. Not thread-safe. The game itself was not traced with the flag on.
