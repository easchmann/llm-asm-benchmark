void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* x1[i] += sum_j A[i][j] * y_1[j]  (row-wise dot product) */
    for (long i = 0; i < n; i++) {
        double acc = x1[i];
        const double *row = A + i * n;
        for (long j = 0; j < n; j++) {
            acc += row[j] * y_1[j];
        }
        x1[i] = acc;
    }

    /* x2[i] += sum_j A[j][i] * y_2[j]
       Loops are interchanged (i inner, j outer) so that consecutive
       iterations touch consecutive memory locations A[j*n + i];
       each x2[i] still accumulates the y_2 terms in increasing j,
       exactly like the reference loop. */
    for (long j = 0; j < n; j++) {
        const double *row = A + j * n;
        const double yj = y_2[j];
        for (long i = 0; i < n; i++) {
            x2[i] += row[i] * yj;
        }
    }
}
