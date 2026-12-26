void sort8(long n, long *a) {
    for (long i = 0; i < n; i += 8) {
        // Insertion sort each block of 8 elements
        for (long j = i + 1; j < i + 8; ++j) {
            long key = a[j];
            long k = j - 1;
            while (k >= i && a[k] > key) {
                a[k + 1] = a[k];
                --k;
            }
            a[k + 1] = key;
        }
    }
}
