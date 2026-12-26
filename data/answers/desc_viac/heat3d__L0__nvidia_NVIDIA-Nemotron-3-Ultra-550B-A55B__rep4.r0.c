void heat3d(long tsteps, long n, double *A, double *B) {
    long t, i, j, k;
    double *A_arr = A;
    double *B_arr = B;

#define AT(X, i, j, k) X[((i) * n + (j)) * n + (k)]

    for (t = 0; t < tsteps; t++) {
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                for (k = 1; k < n - 1; k++) {
                    double a_ijk = AT(A_arr, i, j, k);
                    AT(B_arr, i, j, k) = 0.125 * (AT(A_arr, i + 1, j, k) - 2.0 * a_ijk + AT(A_arr, i - 1, j, k))
                                       + 0.125 * (AT(A_arr, i, j + 1, k) - 2.0 * a_ijk + AT(A_arr, i, j - 1, k))
                                       + 0.125 * (AT(A_arr, i, j, k + 1) - 2.0 * a_ijk + AT(A_arr, i, j, k - 1))
                                       + a_ijk;
                }
            }
        }
        for (i = 1; i < n - 1; i++) {
            for (j = 1; j < n - 1; j++) {
                for (k = 1; k < n - 1; k++) {
                    double b_ijk = AT(B_arr, i, j, k);
                    AT(A_arr, i, j, k) = 0.125 * (AT(B_arr, i + 1, j, k) - 2.0 * b_ijk + AT(B_arr, i - 1, j, k))
                                       + 0.125 * (AT(B_arr, i, j + 1, k) - 2.0 * b_ijk + AT(B_arr, i, j - 1, k))
                                       + 0.125 * (AT(B_arr, i, j, k + 1) - 2.0 * b_ijk + AT(B_arr, i, j, k - 1))
                                       + b_ijk;
                }
            }
        }
    }

#undef AT
}
