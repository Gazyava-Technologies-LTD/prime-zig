#include "prime.h"
#include <inttypes.h>
#include <stdio.h>

int main(void) {
    prime_iterator it;
    prime_u128 a = {1, 0}, b = {30, 0}, p;
    prime_iter_init(&it, &a, &b, 0);
    while (prime_iter_next(&it, &p) == PRIME_OK)
        printf("%" PRIu64 "\n", p.lo);
    return 0;
}
