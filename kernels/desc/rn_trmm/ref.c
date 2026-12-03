void ref_tri_left_apply(double *X, long cols, const double *L, double factor, long dim)
{
    for (long j = 0; j < cols; j++)
        for (long i = 0; i < dim; i++) {
            for (long k = i + 1; k < dim; k++)
                X[j * dim + i] += L[i * dim + k] * X[j * dim + k];
            X[j * dim + i] = factor * X[j * dim + i];
        }
}
