void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        long *p = a + base;

        /* Insertion sort for each fixed-size group of eight elements. */
        for (long i = 1; i < 8; ++i) {
            long value = p[i];
            long j = i;

            while (j > 0 && p[j - 1] > value) {
                p[j] = p[j - 1];
                --j;
            }

            p[j] = value;
        }
    }
}
