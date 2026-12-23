/*
 * scal - scale an array of doubles in place:
 *
 *     x[i] <- a * x[i]      for i = 0, ..., n-1
 *
 * Parameters:
 *     n  - number of elements in x (n >= 1)
 *     a  - the scale factor
 *     x  - pointer to the array (input/output), n doubles, updated in place
 *
 * No standard library headers are needed.
 */

void scal(long n, double a, double *x)
{
    /* x is the only array referenced by this function, so the accesses
     * through xp cannot alias anything else -- telling the compiler so
     * lets it use unblocked, fully vectorizable code. */
    double *restrict xp = x;
    long i;

    /* Defensive: nothing to do for a non-positive length. */
    if (n <= 0) {
        return;
    }

    for (i = 0; i < n; ++i) {
        xp[i] = a * xp[i];
    }
}
