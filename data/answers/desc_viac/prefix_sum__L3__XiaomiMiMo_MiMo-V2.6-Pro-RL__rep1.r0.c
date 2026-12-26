/* prefix_sum.c
 *
 * Computes the inclusive prefix sum of the n elements of a:
 *
 *     out[i] = a[0] + a[1] + ... + a[i]     for 0 <= i < n
 *
 * a and out are non-overlapping arrays of n long elements, and n >= 1
 * (an early guard also makes n <= 0 a harmless no-op).
 *
 * Plain C11, no external headers required.
 */

void prefix_sum(long n, const long *a, long *out)
{
    /* Local restrict-qualified views let the compiler assume that the
       input and output streams never alias, which is true by contract
       and helps it schedule loads/stores against the running sum. */
    const long *restrict p = a;
    long *restrict o = out;
    const long *end;
    long sum;

    if (n <= 0) {
        return;
    }

    end = p + n;
    sum = 0;

    /* Single running accumulator: every element is loaded once, added
       once, and stored once, with no temporary arrays or recursion. */
    do {
        sum += *p++;
        *o++ = sum;
    } while (p != end);
}
