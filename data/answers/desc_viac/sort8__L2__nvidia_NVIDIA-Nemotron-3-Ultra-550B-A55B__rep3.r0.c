void sort8(long n, long *a) {
    for (long g = 0; g < n; g += 8) {
        long *b = a + g;
        /* Insertion sort for 8 elements */
        for (int i = 1; i < 8; ++i) {
            long key = b[i];
            int j = i - 1;
            while (j >= 0 && b[j] > key) {
                b[j + 1] = b[j];
                --j;
            }
            b[j + 1] = key;
        }
    }
}
