void scal(long n, double a, double *x)
{
    double *end = x + n;
    while (x < end) {
        *x++ *= a;
    }
}
