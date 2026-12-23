void sort8(long n, long *a)
{
    for (long i = 0; i < n; i += 8) {
        long *p = a + i;
        /* Optimal 19-comparator sorting network for 8 elements */
#define SWAP(x, y) do {                                           \
            if (p[x] > p[y]) {                                    \
                long t_ = p[x]; p[x] = p[y]; p[y] = t_;           \
            }                                                     \
        } while (0)
        SWAP(0, 2); SWAP(1, 3); SWAP(4, 6); SWAP(5, 7);
        SWAP(0, 4); SWAP(1, 5); SWAP(2, 6); SWAP(3, 7);
        SWAP(0, 1); SWAP(2, 3); SWAP(4, 5); SWAP(6, 7);
        SWAP(2, 4); SWAP(3, 5);
        SWAP(1, 4); SWAP(3, 6);
        SWAP(1, 2); SWAP(3, 4); SWAP(5, 6);
#undef SWAP
    }
}
