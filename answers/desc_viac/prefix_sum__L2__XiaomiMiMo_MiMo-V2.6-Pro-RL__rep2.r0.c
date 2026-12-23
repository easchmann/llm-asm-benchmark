/* Inclusive prefix sum:  out[i] = a[0] + a[1] + ... + a[i],  0 <= i < n.
 *
 * Implementation notes
 * --------------------
 *  * The accumulation is performed in unsigned long and the result is stored
 *    through an unsigned long pointer.  On two's-complement targets (x86-64)
 *    the stored bit patterns are exactly the corresponding signed results,
 *    while this formulation never triggers the signed-overflow undefined
 *    behaviour of C11.  Accessing a `long` object through an `unsigned long`
 *    lvalue is allowed by C11 (6.5p7: "the signed or unsigned type
 *    corresponding to the effective type"), so no strict-aliasing violation
 *    is introduced.
 *
 *  * The contract guarantees that a and out do not overlap.  That knowledge is
 *    handed to the optimiser through restrict-qualified local pointers, so no
 *    load/store alias checks and no conservative scheduling barriers are
 *    generated for the streaming loop.
 *
 *  * The computation is inherently a single recurrences, so the loop is kept
 *    as a plain streaming loop: one load, one add and one store per element,
 *    with no extra arithmetic, which is optimal in terms of work and maps
 *    directly onto the hardware's load/store bandwidth.
 */

void prefix_sum(long n, const long *a, long *out)
{
    const unsigned long * restrict pa = (const unsigned long *)a;
    unsigned long * restrict po = (unsigned long *)out;

    unsigned long acc = 0;
    long i = 0;

    for (; i < n; ++i) {
        acc = acc + pa[i];
        po[i] = acc;
    }
}
