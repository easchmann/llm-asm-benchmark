void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        long *group = a + base;

        for (long i = 1; i < 8; ++i) {
            long value = group[i];
            long j = i;

            while (j > 0 && group[j - 1] > value) {
                group[j] = group[j - 1];
                --j;
            }

            group[j] = value;
        }
    }
}
