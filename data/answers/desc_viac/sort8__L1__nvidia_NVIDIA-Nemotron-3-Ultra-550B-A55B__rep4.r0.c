void sort8(long n, long *a)
{
    for (long i = 0; i < n; i += 8) {
        long *base = a + i;
        /* insertion sort on the 8 elements */
        for (int j = 1; j < 8; ++j) {
            long key = base[j];
            int k = j - 1;
            while (k >= 0 && base[k] > key) {
                base[k + 1] = base[k];
                --k;
            }
            base[k + 1] = key;
        }
    }
}
