void sort8(long n, long *a) {
    for (long i = 0; i < n; i += 8) {
        // Sort the 8-element block starting at a[i] using insertion sort
        for (int j = 1; j < 8; j++) {
            long key = a[i + j];
            int k = j - 1;
            while (k >= 0 && a[i + k] > key) {
                a[i + k + 1] = a[i + k];
                k--;
            }
            a[i + k + 1] = key;
        }
    }
}
