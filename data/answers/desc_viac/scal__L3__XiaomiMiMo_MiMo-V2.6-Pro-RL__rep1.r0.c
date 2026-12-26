/* scal: x <- a * x (element-wise, in place) */

void scal(long n, double a, double *x)
{
    long i;

    for (i = 0; i < n; ++i) {
        x[i] = a * x[i];
    }
}
