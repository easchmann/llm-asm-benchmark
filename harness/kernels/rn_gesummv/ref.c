void ref_combo_matvec(double *out, const double *Q, double b2, long n, double *work, const double *P, double a1, const double *xv)
{
    for (long i = 0; i < n; i++) {
        work[i] = 0.0;
        out[i] = 0.0;
    }
    for (long j = 0; j < n; j++)
        for (long i = 0; i < n; i++) {
            work[i] = P[j * n + i] * xv[j] + work[i];
            out[i] = Q[j * n + i] * xv[j] + out[i];
        }
    for (long i = 0; i < n; i++)
        out[i] = a1 * work[i] + b2 * out[i];
}
