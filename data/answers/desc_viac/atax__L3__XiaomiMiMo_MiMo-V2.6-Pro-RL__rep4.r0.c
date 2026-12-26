void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
{
    const double *restrict rA = A;
    const double *restrict rx = x;
    double *restrict ry = y;
    double *restrict rtmp = tmp;

    long i, j;

    /* tmp = A * x :  tmp[i] = sum_j A[i][j] * x[j] */
    for (i = 0; i < m; ++i) {
        const double *row = rA + i * n;
        double s = 0.0;

        j = 0;
        for (; j + 3 < n; j += 4) {
            s += row[j]     * rx[j];
            s += row[j + 1] * rx[j + 1];
            s += row[j + 2] * rx[j + 2];
            s += row[j + 3] * rx[j + 3];
        }
        for (; j < n; ++j) {
            s += row[j] * rx[j];
        }

        rtmp[i] = s;
    }

    /* y = A^T * tmp :  y[j] = sum_i A[i][j] * tmp[i] */
    for (j = 0; j < n; ++j) {
        ry[j] = 0.0;
    }

    for (i = 0; i < m; ++i) {
        const double *row = rA + i * n;
        const double t = rtmp[i];

        j = 0;
        for (; j + 3 < n; j += 4) {
            ry[j]     += row[j]     * t;
            ry[j + 1] += row[j + 1] * t;
            ry[j + 2] += row[j + 2] * t;
            ry[j + 3] += row[j + 3] * t;
        }
        for (; j < n; ++j) {
            ry[j] += row[j] * t;
        }
    }
}
