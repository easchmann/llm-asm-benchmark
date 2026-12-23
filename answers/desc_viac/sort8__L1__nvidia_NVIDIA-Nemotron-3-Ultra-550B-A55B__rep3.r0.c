void sort8(long n, long *a) {
    for (long start = 0; start < n; start += 8) {
        // Insertion sort for the 8-element group starting at 'start'
        for (long i = 1; i < 8; i++) {
            long key = a[start + i];
            long j = i - 1;
            while (j >= 0 && a[start + j] > key) {
                a[start + j + 1] = a[start + j];
                j--;
            }
            a[start + j + 1] = key;
        }
    }
}
