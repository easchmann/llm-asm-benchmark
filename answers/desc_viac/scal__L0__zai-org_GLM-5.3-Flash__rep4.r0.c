/* Scale a vector in place: x[i] = a * x[i] for i = 0 .. n-1. */
void scal(long n, double a, double *x)
{
    for (long i = 0; i < n; i++) {
        x[i] = a * x[i];
    }
}
