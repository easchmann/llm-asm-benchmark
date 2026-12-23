void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    /* The caller guarantees that no two arrays overlap, so local restrict
       pointers let the compiler optimize without signedness/aliasing doubts. */
    double *restrict px1 = x1;
    double *restrict px2 = x2;
    const double *restrict py1 = y_1;
    const double *restrict py2 = y_2;
    const double *restrict pA = A;

    for (long i = 0; i < n; i++) {
        const double *row = pA + i * n;
        double dot = 0.0;          /* accumulates (A * y_1)[i]      */
        double y2i = py2[i];       /* scalar for (A^T * y_2) update */

        /* Walk row i of A once, computing both products simultaneously:
             x1[i] += sum_j A[i][j] * y_1[j]
             x2[j] += A[i][j] * y_2[i]  for all j                   */
        for (long j = 0; j < n; j++) {
            double aij = row[j];
            dot += aij * py1[j];
            px2[j] += aij * y2i;
        }

        px1[i] += dot;
    }
}
