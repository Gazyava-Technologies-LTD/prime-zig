#include "prime.h"
#include <assert.h>

static int trial(unsigned n) {
    for (unsigned i = 2; i * i <= n; ++i)
        if (n % i == 0) return 0;
    return n >= 2;
}

int main(void) {
    _Static_assert(sizeof(prime_iterator) == 6400 && _Alignof(prime_iterator) == 16, "ABI");
    prime_u128 a = {1, 0}, b = {10, 0}, out, wide = {13, 1};
    prime_u128 max = {UINT64_MAX, UINT64_MAX};
    prime_u256 sum;
    uint8_t flag;
    assert(prime_is_prime(&wide) && prime_is_prob_prime(&wide, 16));
    assert(prime_next(&max, &out) == PRIME_NONE);
    assert(prime_prev(&a, &out) == PRIME_NONE);
    assert(prime_is_sophie_germain(&max, &flag) == PRIME_NONE);
    assert(prime_is_sophie_germain(&(prime_u128){11}, &flag) == PRIME_OK && flag);
    assert(prime_is_power(&(prime_u128){27}) && prime_is_twin(&(prime_u128){11}));
    assert(prime_is_safe(&(prime_u128){23}) && prime_is_mersenne(&(prime_u128){127}));
    assert(prime_is_palindrome(&(prime_u128){131}));
    assert(!prime_gap(&(prime_u128){7}, &out) && out.lo == 4);
    assert(!prime_nth(&(prime_u128){100}, &out) && out.lo == 541);
    prime_sum(&a, &b, &sum);
    assert(sum.words[0] == 17 && !sum.words[1] && !sum.words[2] && !sum.words[3]);
    prime_sum(&wide, &wide, &sum);
    assert(sum.words[0] == 13 && sum.words[1] == 1);
    prime_count(&a, &b, &out);
    assert(out.lo == 4 && !out.hi);
    assert(prime_count_parallel(&a, &b, 0, &out) == PRIME_WORKERS);
    assert(!prime_count_parallel(&a, &(prime_u128){1000000}, 3, &out) && out.lo == 78498);
    prime_iterator it;
    prime_iter_init(&it, &a, &b, 1);
    assert(!prime_iter_next(&it, &out) && out.lo == 7);
    prime_iter_reset(&it, &wide, &wide);
    assert(!prime_iter_next(&it, &out) && out.lo == 13 && out.hi == 1);
    assert(prime_iter_next(&it, &out) == PRIME_NONE);
    assert(prime_iter_next(&it, &out) == PRIME_NONE);
    prime_u128 values[513];
    uint8_t flags[513];
    for (unsigned i = 0; i < 513; ++i) values[i] = (prime_u128){i};
    assert(prime_batch(values, 513, flags, 512) == PRIME_LENGTH);
    assert(!prime_batch(values, 513, flags, 513));
    for (unsigned i = 0; i < 513; ++i) assert(flags[i] == trial(i));

    uint32_t seed = 41;
    for (unsigned run = 0; run < 64; ++run) {
        seed = seed * 1664525u + 1013904223u;
        unsigned start = seed % 65536, len = seed % 514;
        for (unsigned i = 0; i < len; ++i) values[i] = (prime_u128){start + i};
        assert(!prime_batch(values, len, flags, len));
        a.lo = start;
        b.lo = start + len;
        prime_iter_reset(&it, &a, &b);
        for (unsigned i = len + 1; i > 0; --i) {
            unsigned n = start + i - 1;
            int expected = trial(n);
            if (i <= len) assert(flags[i - 1] == expected);
            if (!expected) continue;
            assert(prime_iter_next(&it, &out) == PRIME_OK);
            assert(out.lo == n && !out.hi);
        }
        assert(prime_iter_next(&it, &out) == PRIME_NONE);
    }
}
