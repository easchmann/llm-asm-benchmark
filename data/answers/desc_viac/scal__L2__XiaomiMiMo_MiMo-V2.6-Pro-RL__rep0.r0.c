void scal(long n, double a, double *x)
{
    long i;

    /* n >= 1 by contract; scale the vector in place */
    for (i = 0; i < n; ++i) {
        double xi = x[i];
        x[i] = xi * a;
    }
}
