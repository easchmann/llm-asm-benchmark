void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx) {
    for (long i = 0; i < q; ++i) {
        long key = keys[i];
        long left = 0;
        long right = n;
        while (left < right) {
            long mid = left + (right - left) / 2;
            if (sorted[mid] < key) {
                left = mid + 1;
            } else {
                right = mid;
            }
        }
        idx[i] = left;
    }
}
