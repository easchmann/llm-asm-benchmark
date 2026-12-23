/*
 * prefix_sum: out[i] = a[0] + a[1] + ... + a[i]  for 0 <= i < n
 *
 * The running total is serial by construction: every output value depends
 * on the next one, so nothing here can be vectorised or otherwise parallelised.
 * What *can* be improved is the loop overhead per element, which is what the
 * 8-way unrolled core and the simple tail loop below keep minimal.
 *
 * The input is read through a volatile-qualified view purely to stop the
 * compiler from folding the load into the dependent add
 * ("add %reg, (%mem)").  A fused load+add puts the memory access latency
 * (typically 5-6 cycles) on the critical path of the accumulator, while a
 * separate load followed by a register-register add costs only one cycle per
 * element.  The access itself is still an ordinary load; no result is
 * affected, and nothing else may be reordered about that drain of reads.
 */

void prefix_sum(long n, const long *a, long *out)
{
    const volatile long *src = (const volatile long *)a;
    long *dst = out;
    long s = 0;          /* running total, kept in a register end-to-end */
    long i = 0;

    /* Bulk: repeatedly move the per-iteration counter/cmp/branch over 8
       elements per unrolled step. */
    for (; i + 8 <= n; i += 8) {
        long v;

        v = src[i + 0]; s += v; dst[i + 0] = s;
        v = src[i + 1]; s += v; dst[i + 1] = s;
        v = src[i + 2]; s += v; dst[i + 2] = s;
        v = src[i + 3]; s += v; dst[i + 3] = s;
        v = src[i + 4]; s += v; dst[i + 4] = s;
        v = src[i + 5]; s += v; dst[i + 5] = s;
        v = src[i + 6]; s += v; dst[i + 6] = s;
        v = src[i + 7]; s += v; dst[i + 7] = s;
    }

    /* Tail: remaining 0..7 elements. */
    for (; i < n; ++i) {
        long v = src[i];
        s += v;
        dst[i] = s;
    }
}
