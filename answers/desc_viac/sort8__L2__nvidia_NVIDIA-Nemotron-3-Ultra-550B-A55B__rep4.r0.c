void sort8(long n, long *a) {
    for (long g = 0; g < n; g += 8) {
        long *b = a + g;

        /* Waksman's 19-comparator sorting network for 8 elements */
        #define CS(i, j) do { if (b[i] > b[j]) { long t = b[i]; b[i] = b[j]; b[j] = t; } } while (0)

        CS(0, 1);
        CS(2, 3);
        CS(4, 5);
        CS(6, 7);
        CS(0, 2);
        CS(1, 3);
        CS(4, 6);
        CS(5, 7);
        CS(1, 2);
        CS(5, 6);
        CS(0, 4);
        CS(1, 5);
        CS(2, 6);
        CS(3, 7);
        CS(2, 4);
        CS(3, 5);
        CS(1, 2);
        CS(3, 4);
        CS(5, 6);

        #undef CS
    }
}
