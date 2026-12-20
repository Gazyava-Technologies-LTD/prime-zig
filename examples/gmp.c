#include <gmp.h>
#include <stdint.h>

/* Include conversion and temporary storage in the cost of each query. */
uint64_t gmp_query(uint64_t lo, uint64_t hi, int next) {
    uint64_t words[] = {lo, hi};
    mpz_t n;
    mpz_init(n);
    mpz_import(n, 2, -1, sizeof(uint64_t), 0, 0, words);
    uint64_t result;
    if (next) {
        mpz_nextprime(n, n);
        result = mpz_get_ui(n);
    } else {
        result = mpz_probab_prime_p(n, 16) != 0;
    }
    mpz_clear(n);
    return result;
}
