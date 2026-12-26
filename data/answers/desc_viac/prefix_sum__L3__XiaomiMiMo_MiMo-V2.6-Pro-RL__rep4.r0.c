/*
 * prefix_sum - inclusive prefix sums of a long array.
 *
 *   out[i] = a[0] + a[1] + ... + a[i]    for 0 <= i < n
 *
 * Notes:
 *  - a and out must not overlap (they are assumed not to).
 *  - The recurrence out[i] = out[i-1] + a[i] is inherently serial, so the
 *    loop is kept dependency-light and straight-line: one accumulator and
 *    a single streaming load/store per element, which is what the hardware
 *    can sustain (the store pipeline limits this to about one element per
 *    cycle), so no extra passes or splitting tricks are beneficial here.
 *  - No standard library facilities are required.
 */

void prefix_sum(long n, const long *a, long *out)
{
    const long *end = a + n;
    long acc = 0;

    for (; a != end; ++a, ++out) {
        acc += *a;
        *out = acc;
    }
}
