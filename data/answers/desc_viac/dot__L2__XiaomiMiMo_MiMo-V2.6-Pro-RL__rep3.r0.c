/*
 * dot.c
 *
 * Dot product of two double-precision vectors:
 *
 *     result = sum_{i=0}^{n-1} x[i] * y[i]
 *
 * x and y each hold n elements; n >= 1.
 */

double dot(long n, const double *x, const double *y)
{
    double sum = 0.0;
    long i;

    for (i = 0; i < n; i++) {
        sum += x[i] * y[i];
    }

    return sum;
}
