void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    for (long i = 0; i < n; i++) {
        double s1 = 0.0;
        double s2 = 0.0;
        const double *Ai = A + i * n;

        for (long j = 0; j < n; j++) {
            s1 += Ai[j] * y_1[j];   /* (A y_1)[i] */
            s2 += A[j * n + i] * y_2[j]; /* (A^T y_2)[i] */
        }

        x1[i] += s1;
        x2[i] += s2;
    }
}
