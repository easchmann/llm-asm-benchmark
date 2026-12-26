/* prefix_sum: inclusive prefix sum, out[i] = a[0] + ... + a[i], 0 <= i < n.
 *
 * Plain C11.  No headers needed: the function uses no library facilities.
 *
 * The accumulation is done in an unsigned long so that the arithmetic is
 * well defined even if the running total wraps (the C11 result would be
 * undefined behaviour there).  On gcc/x86-64 Linux this yields the usual
 * two's-complement modular sum, i.e. exactly the same bit pattern as a
 * non-overflowing long sum.
 *
 * The loop is deliberately kept in this simple shape: one load, one add and
 * one store per element, with a single register-carried dependency chain of
 * 1-cycle adds.  Any competent gcc optimiser (-O2/-O3) will keep the
 * accumulator in a register, unroll as it sees fit, and turn "acc += a[i]"
 * into a single load-op instruction, giving throughput limited by memory
 * rather than by the code.
 */

void prefix_sum(long n, const long *a, long *out)
{
    /* Non-overlapping links may be advertised to the compiler with restrict,
     * which allows it to keep the two pointer streams independent. */
    const long *restrict ap = a;
    long *restrict op = out;

    unsigned long acc = 0UL;
    long i;

    for (i = 0; i < n; ++i) {
        acc += (unsigned long)ap[i];
        op[i] = (long)acc;
    }
}
