void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        for (long i = base + 1; i < base + 8; ++i) {
            long value = a[i];
            long j = i;

            while (j > base && a[j - 1] > value) {
                a[j] = a[j - 1];
                --j;
            }
            a[j] = value;
        }
    }
}
