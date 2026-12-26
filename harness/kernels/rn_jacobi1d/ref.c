void ref_avg3_sweeps(double *w, long reps, double *u, long len)
{
    for (long t = 0; t < reps; t++) {
        for (long i = 1; i < len - 1; i++)
            w[i] = (u[i - 1] + u[i] + u[i + 1]) / 3.0;
        for (long i = 1; i < len - 1; i++)
            u[i] = (w[i - 1] + w[i] + w[i + 1]) / 3.0;
    }
}
