/* prefix_sum.c
 *
 * Computes the inclusive prefix sum of an array of long values.
 *
 * For each index i in [0, n):
 *     out[i] = a[0] + a[1] + ... + a[i]
 *
 * The running total is accumulated into a local variable so each
 * output element is produced with a single load and store, and the
 * loop body is simple enough for the compiler to pipeline well.
 */
void prefix_sum(long n, const long *a, long *out)
{
    long acc = 0;
    for (long i = 0; i < n; i++) {
        acc += a[i];
        out[i] = acc;
    }
}
