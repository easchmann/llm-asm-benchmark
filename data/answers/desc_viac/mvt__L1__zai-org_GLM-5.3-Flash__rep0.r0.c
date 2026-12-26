#include <stddef.h>

void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
{
    long i, j;

    if (n <= 0)
        return;

    /* x1[i] <- x1[i] + sum_j A[i][j] * y_1[j]
       Iterate over rows of A (row-major), inner loop is contiguous. */
    for (i = 0; i < n; i++) {
        const double *row = A + (size_t)i * n;
        double sum = 0.0;
        for (j = 0; j < n; j++)
            sum += row[j] * y_1[j];
        x1[i] += sum;
    }

    /* x2[i] <- x2[i] + sum_j A[j][i] * y_2[j]
       Written as: for each row j, for each column i: x2[i] += A[j][i] * y_2[j].
       This keeps the inner loop over contiguous memory in A (row-major),
       while x2 is small enough to stay hot in cache. */
    for (j = 0; j < n; j++) {
        const double *row = A + (size_t)j * n;
        const double y = y_2[j];
        for (i = 0; i < n; i++)
            x2[i] += row[i] * y;
    }
}
