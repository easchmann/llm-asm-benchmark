void ref_blend_product(double *P, const double *U, double s, const double *V, long rows, double t, long cols, long inner)
{
    for (long j = 0; j < cols; j++) {
        for (long i = 0; i < rows; i++)
            P[j * rows + i] *= t;
        for (long k = 0; k < inner; k++)
            for (long i = 0; i < rows; i++)
                P[j * rows + i] += s * U[k * rows + i] * V[j * inner + k];
    }
}
