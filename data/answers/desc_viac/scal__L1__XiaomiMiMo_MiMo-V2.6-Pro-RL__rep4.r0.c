void scal(long n, double a, double *x)
{
    double *p = x;
    double *end = x + n;

    while (p < end) {
        *p = a * *p;
        ++p;
    }
}
