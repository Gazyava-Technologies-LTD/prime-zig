#ifndef PRIME_ZIG_H
#define PRIME_ZIG_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#define PRIME_ALIGN alignas(16)
#else
#define PRIME_ALIGN _Alignas(16)
#endif

/* Words are least significant first. All pointers must be valid and
 * non-overlapping for the duration of a call. Flags are 0 or 1. */
typedef struct { uint64_t lo, hi; } prime_u128;
typedef struct { uint64_t words[4]; } prime_u256;
enum { PRIME_OK, PRIME_NONE, PRIME_LENGTH, PRIME_WORKERS, PRIME_THREAD };
/* Caller-owned, 6400 bytes, alignment 16. Initialize before next/reset.
 * Reset keeps the direction. No destructor is needed. */
typedef struct { PRIME_ALIGN unsigned char storage[6400]; } prime_iterator;
#undef PRIME_ALIGN

uint8_t prime_is_prime(const prime_u128 *);
uint8_t prime_is_prob_prime(const prime_u128 *, size_t rounds);
uint8_t prime_is_twin(const prime_u128 *);
uint8_t prime_is_safe(const prime_u128 *);
uint8_t prime_is_mersenne(const prime_u128 *);
uint8_t prime_is_power(const prime_u128 *);
uint8_t prime_is_palindrome(const prime_u128 *);

/* Status functions write the output only on PRIME_OK. PRIME_NONE means
 * no representable answer, undefined gap or exhausted iterator. */
int prime_is_sophie_germain(const prime_u128 *, uint8_t *);
int prime_next(const prime_u128 *, prime_u128 *);
int prime_prev(const prime_u128 *, prime_u128 *);
int prime_gap(const prime_u128 *, prime_u128 *);
int prime_nth(const prime_u128 *, prime_u128 *);
void prime_count(const prime_u128 *, const prime_u128 *, prime_u128 *);
void prime_sum(const prime_u128 *, const prime_u128 *, prime_u256 *);
int prime_count_parallel(const prime_u128 *, const prime_u128 *, size_t workers, prime_u128 *);
int prime_batch(const prime_u128 *, size_t count, uint8_t *, size_t capacity);
void prime_iter_init(prime_iterator *, const prime_u128 *, const prime_u128 *, uint8_t reverse);
void prime_iter_reset(prime_iterator *, const prime_u128 *, const prime_u128 *);
int prime_iter_next(prime_iterator *, prime_u128 *);
#ifdef __cplusplus
}
#endif
#endif
