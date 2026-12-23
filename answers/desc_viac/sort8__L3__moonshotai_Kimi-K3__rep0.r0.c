void sort8(long n, long *a)
{
    for (long base = 0; base < n; base += 8) {
        /* Insertion sort of the 8 elements a[base] .. a[base+7]. */
        for (int j = 1; j < 8; j++) {
            long key = a[base + j];
            int k = j - 1;
            while (k >= 0 && a[base + k] > key) {
                a[base + k + 1] = a[base + k];
                k--;
            }
            a[base + k + 1] = key;
        }
    }
}
