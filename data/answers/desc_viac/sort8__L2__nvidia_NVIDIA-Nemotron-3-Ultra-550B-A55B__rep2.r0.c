void sort8(long n, long *a) {
    for (long i = 0; i < n; i += 8) {
        long *b = a + i;
        /* Optimal sorting network for 8 elements (19 comparators) */
        #define SWAP(x, y) do { if (b[x] > b[y]) { long t = b[x]; b[x] = b[y]; b[y] = t; } } while (0)
        SWAP(0, 1); SWAP(2, 3); SWAP(4, 5); SWAP(6, 7);
        SWAP(0, 2); SWAP(1, 3); SWAP(4, 6); SWAP(5, 7);
        SWAP(1, 2); SWAP(5, 6);
        SWAP(0, 4); SWAP(1, 5); SWAP(2, 6); SWAP(3, 7);
        SWAP(1, 2); SWAP(3, 4); SWAP(5, 6);
        SWAP(2, 3); SWAP(4, 5);
        SWAP(3, 4);
        #undef SWAP
    }
}
