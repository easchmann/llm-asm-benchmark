void sort8(long n, long *a) {
    for (long i = 0; i < n; i += 8) {
        long *b = a + i;
        /* Simple insertion sort for 8 elements */
        for (int j = 1; j < 8; j++) {
            long key = b[j];
            int k = j - 1;
            while (k >= 0 && b[k] > key) {
                b[k + 1] = b[k];
                k--;
            }
            b[k + 1] = key;
        }
    }
}
