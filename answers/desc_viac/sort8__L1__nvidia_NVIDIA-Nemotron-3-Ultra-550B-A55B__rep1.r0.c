void sort8(long n, long *a)
{
    for (long g = 0; g < n; g += 8) {
        long *b = a + g;

        /* 19-comparator optimal sorting network for 8 elements (Knuth, Vol. 3, Sec. 5.3.4) */
        #define CSWAP(i, j) do { if (b[i] > b[j]) { long tmp = b[i]; b[i] = b[j]; b[j] = tmp; } } while (0)

        CSWAP(0, 1);
        CSWAP(2, 3);
        CSWAP(4, 5);
        CSWAP(6, 7);

        CSWAP(0, 2);
        CSWAP(1, 3);
        CSWAP(4, 6);
        CSWAP(5, 7);

        CSWAP(1, 2);
        CSWAP(5, 6);

        CSWAP(0, 4);
        CSWAP(1, 5);
        CSWAP(2, 6);
        CSWAP(3, 7);

        CSWAP(2, 4);
        CSWAP(3, 5);

        CSWAP(1, 2);
        CSWAP(3, 4);
        CSWAP(5, 6);

        CSWAP(2, 3);
        CSWAP(4, 5);

        CSWAP(3, 4);

        #undef CSWAP
    }
}
