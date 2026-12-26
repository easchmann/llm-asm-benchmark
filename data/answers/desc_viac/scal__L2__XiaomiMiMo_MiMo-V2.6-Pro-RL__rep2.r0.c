void scal(long n, double a, double *x)
{
    long i;

    /* x <- a * x, elementwise, in place.
       The loop is written with a straight indexed access so the compiler can
       auto-vectorize it; no special values of n, a or none are assumed.
       NaNs, infinities and signed zeros are handled by the normal IEEE-754
       semantics of the multiplication a * x[i]. */
    for (i = 0; i < n; ++i) {
        x[i] = a * x[i];
    }
}
