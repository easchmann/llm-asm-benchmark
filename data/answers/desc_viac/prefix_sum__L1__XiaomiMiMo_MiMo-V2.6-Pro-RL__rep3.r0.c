/* Inclusive running prefix sum:
 *
 *     s = 0
 *     for i in [0, n):  s = s + a[i];  out[i] = s
 *
 * Implementation notes
 * --------------------
 *  * The running sum is accumulated in an unsigned long.  On the target this
 *    gives exactly the two's-complement wrap-around behaviour of the reference
 *    (i.e. the value that an x86-64 `add` produces), while being fully defined
 *    even when the mathematical sum does not fit in 64 bits -- plain signed
 *    `long` addition that overflows would be undefined behaviour in C.  On
 *    x86-64 this compiles to the same `add` instruction, so it is free.
 *
 *  * The adds form a real loop-carried dependence chain (s[i] needs s[i-1]),
 *    so there is nothing for a vectoriser to exploit; the plain scalar code is
 *    the right shape.  The inner loop is nevertheless kept tight: four loads
 *    are taken up front (so the OoO core has them in flight before the adds
 *    chain), four adds/stores are issued in one iteration (less loop overhead),
 *    and the remainder is handled by a short scalar tail.
 *
 *  * `a` and `out` are known not to overlap, so the restrict-qualified local
 *    pointers let the compiler skip aliasing checks.
 */

void prefix_sum(long n, const long *a, long *out)
{
    const unsigned long * restrict p = (const unsigned long *)a;
    unsigned long * restrict o = (unsigned long *)out;
    unsigned long s = 0;
    long k = n;

    for (; k >= 4; k -= 4) {
        unsigned long x0 = p[0];
        unsigned long x1 = p[1];
        unsigned long x2 = p[2];
        unsigned long x3 = p[3];

        s += x0; o[0] = s;
        s += x1; o[1] = s;
        s += x2; o[2] = s;
        s += x3; o[3] = s;

        p += 4;
        o += 4;
    }

    for (; k > 0; --k) {
        s += *p++;
        *o++ = s;
    }
}
