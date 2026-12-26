/* prefix_sum.c
 *
 * Computes the inclusive prefix sum of an array of n 64-bit signed
 * integers (type long on x86-64 Linux).
 *
 *   a   : input array with n elements
 *   out : output array with n elements (initial contents undefined)
 *
 * a and out do not overlap, and n >= 1.
 */

void prefix_sum(long n, const long *a, long *out)
{
    /* restrict-qualified local copies let the compiler exploit the
     * guaranteed non-overlap of 'a' and 'out' when scheduling the
     * loop, per C11 6.7.3.1.  The function's parameter list is
     * unchanged from the required signature. */
    const long *restrict ap = a;
    long *restrict op = out;

    long s = 0;
    for (long i = 0; i < n; i++) {
        s += ap[i];
        op[i] = s;
    }
}
