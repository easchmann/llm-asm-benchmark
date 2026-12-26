/* axpy: y := a*x + y  (element-wise, in place) */

void axpy(long n, double a, const double *x, double *y)
{
    /* The problem guarantees that x and y do not overlap, so the
       restrict-qualified local views let the compiler assume the two
       arrays are independent and generate straight-line vector code
       without runtime alias checks. */
    const double *restrict x_r = x;
    double *restrict y_r = y;
    long i;

    for (i = 0; i < n; ++i) {
        y_r[i] += a * x_r[i];
    }
}
