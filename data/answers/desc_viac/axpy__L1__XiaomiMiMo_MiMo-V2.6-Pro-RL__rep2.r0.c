/* axpy: y[i] <- a * x[i] + y[i]  for i = 0 .. n-1 */

void axpy(long n, double a, const double *x, double *y)
{
    /* The caller guarantees that x and y do not overlap.  Re-stating that
       with restrict on the *local* pointers (the declared signature is left
       untouched) removes any need for the compiler to emit runtime alias
       checks, so the loop can be auto-vectorized directly. */
    const double *restrict xp = x;
    double *restrict yp = y;

    for (long i = 0; i < n; ++i) {
        yp[i] = a * xp[i] + yp[i];
    }
}
