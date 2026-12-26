/* sort8: sorts each block of 8 consecutive elements independently */
void sort8(long n, long *a) {
    for (long g = 0; g < n/8; ++g) {
        long *p = a + 8*g;
        /* insertion sort on 8 elements */
        for (long i = 1; i < 8; ++i) {
            long key = p[i];
            long j = i - 1;
            while (j >= 0 && p[j] > key) {
                p[j+1] = p[j];
                --j;
            }
            p[j+1] = key;
        }
    }
}
