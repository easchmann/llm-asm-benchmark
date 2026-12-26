void jacobi2d(long tsteps, long n, double *A, double *B)
{
    for (long t = 0; t < tsteps; t++) {
        /* Update interior of B from A */
        for (long i = 1; i < n - 1; i++) {
            const double *aC = A + i * n;
            const double *aU = aC - n;
            const double *aD = aC + n;
            double *bC = B + i * n;
            for (long j = 1; j < n - 1; j++) {
                bC[j] = 0.2 * (aC[j] + aC[j - 1] + aC[j + 1]
                               + aU[j] + aD[j]);
            }
        }
        /* Update interior of A from B */
        for (long i = 1; i < n - 1; i++) {
            const double *bC = B + i * n;
            const double *bU = bC - n;
            const double *bD = bC + n;
            double *aC = A + i * n;
            for (long j = 1; j < n - 1; j++) {
                aC[j] = 0.2 * (bC[j] + bC[j - 1] + bC[j + 1]
                               + bU[j] + bD[j]);
            }
        }
    }
}
