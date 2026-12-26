void sort8(long n, long *a) {
    // n is a positive multiple of 8
    for (long i = 0; i < n; i += 8) {
        // Insertion sort for each group of 8 elements
        for (long j = 1; j < 8; ++j) {
            long key = a[i + j];
            long k = j - 1;
            while (k >= 0 && a[i + k] > key) {
                a[i + k + 1] = a[i + k];
                --k;
            }
            a[i + k + 1] = key;
        }
    }
}
