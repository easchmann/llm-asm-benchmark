/* prefix_sum.c
 *
 * Computes the inclusive prefix (running) sum of an array of longs.
 * out[i] = a[0] + a[1] + ... + a[i]
 *
 * Plain C11, no external dependencies.
 */

void prefix_sum(long n, const long *a, long *out)
{
    long running = 0;

    for (long i = 0; i < n; ++i) {
        running += a[i];
        out[i] = running;
    }
}
