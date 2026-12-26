static inline void cmp_swap(long *x, long *y) {
    if (*x > *y) {
        long tmp = *x;
        *x = *y;
        *y = tmp;
    }
}

static void sort8_chunk(long *a) {
    /* Batcher's odd-even merge sort network for 8 elements (20 comparators) */
    cmp_swap(&a[0], &a[1]);
    cmp_swap(&a[2], &a[3]);
    cmp_swap(&a[4], &a[5]);
    cmp_swap(&a[6], &a[7]);

    cmp_swap(&a[0], &a[2]);
    cmp_swap(&a[1], &a[3]);
    cmp_swap(&a[4], &a[6]);
    cmp_swap(&a[5], &a[7]);

    cmp_swap(&a[1], &a[2]);
    cmp_swap(&a[5], &a[6]);

    cmp_swap(&a[0], &a[4]);
    cmp_swap(&a[1], &a[5]);
    cmp_swap(&a[2], &a[6]);
    cmp_swap(&a[3], &a[7]);

    cmp_swap(&a[2], &a[4]);
    cmp_swap(&a[3], &a[5]);

    cmp_swap(&a[3], &a[4]);

    cmp_swap(&a[1], &a[2]);
    cmp_swap(&a[3], &a[4]);
    cmp_swap(&a[5], &a[6]);
}

void sort8(long n, long *a) {
    for (long i = 0; i < n; i += 8) {
        sort8_chunk(a + i);
    }
}
