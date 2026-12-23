/*
 * prefix_sum - inclusive prefix ("scan") sum over 64-bit signed integers.
 *
 *   s <- 0
 *   for i = 0 .. n-1:  s <- s + a[i];  out[i] <- s
 *
 * Memory model:
 *   - a  : n elements, read only
 *   - out: n elements, write only (initial contents undefined)
 *   - a and out do not overlap
 *   - n >= 1
 *
 * Plain C11, no headers required.  The accumulation variable is a scalar
 * loop-carried recurrence; keeping the loop body minimal (one load, one
 * dependent add, one store) is what lets GCC emit the tightest possible
 * core loop, while the local __restrict pointers mirror the guaranteed
 * non-aliasing of the two buffers so the compiler may freely order the
 * loads and stores.
 */

void prefix_sum(long n, const long *a, long *out)
{
    long * __restrict o = out;
    const long * __restrict p = a;

    long s = 0L;
    long i = 0L;

    for (; i < n; ++i) {
        s += p[i];
        o[i] = s;
    }
}
