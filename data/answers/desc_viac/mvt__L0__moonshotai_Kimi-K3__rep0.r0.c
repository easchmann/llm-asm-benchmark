void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* x1 = x1 + A * y_1  (row-wise traversal of A) */
    for (long i = 0; i < n; i++) {
        const double *Ai = A + i * n;
        double s = x1[i];
        for (long j = 0; j < n; j++)
            s += Ai[j] * y_1[j];
        x1[i] = s;
    }

    /* x2 = x2 + A^T * y_2.
       Loops are interchanged so A is traversed row-by-row
       (x2[i] still accumulates its contributions in increasing j
       order, so the result is identical). */
    for (long j = 0; j < n; j++) {
        const double *Aj = A + j * n;
        const double yj = y_2[j];
        for (long i = 0; i < n; i++)
            x2[i] += Aj[i] * yj;
    }
}
