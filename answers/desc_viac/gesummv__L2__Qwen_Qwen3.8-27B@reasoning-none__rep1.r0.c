void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
{
    long i, j;
    
    for (i = 0; i < n; i++) {
        double ax = 0.0;
        double bx = 0.0;
        
        for (j = 0; j < n; j++) {
            ax += A[i * n + j] * x[j];
            bx += B[i * n + j] * x[j];
        }
        
        tmp[i] = ax;
        y[i] = alpha * ax + beta * bx;
    }
}
