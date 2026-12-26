void sort8(long n, long *a) {
    for (long i = 0; i < n; i += 8) {
        long *arr = a + i;
        for (int j = 1; j < 8; j++) {
            long key = arr[j];
            int k = j - 1;
            while (k >= 0 && arr[k] > key) {
                arr[k + 1] = arr[k];
                k--;
            }
            arr[k + 1] = key;
        }
    }
}
