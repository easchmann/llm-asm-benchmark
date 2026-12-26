void axpy(long n, double a, const double *x, double *y)
{
    /* x and y are guaranteed not to overlap, so restrict is valid here. */
    const double *restrict xr = x;
    double *restrict yr = y;

    long i = 0;

    /* Handle the remainder so the main loop runs in blocks of 8. */
    long head = n & 7;
    for (; i < head; i++)
        yr[i] = a * xr[i] + yr[i];

    /* Main loop, unrolled 8 times. */
    for (; i < n; i += 8) {
        yr[i + 0] = a * xr[i + 0] + yr[i + 0];
        yr[i + 1] = a * xr[i + 1] + yr[i + 1];
        yr[i + 2] = a * xr[i + 2] + yr[i + 2];
        yr[i + 3] = a * xr[i + 3] + yr[i + 3];
        yr[i + 4] = a * xr[i + 4] + yr[i + 4];
        yr[i + 5] = a * xr[i + 5] + yr[i + 5];
        yr[i + 6] = a * xr[i + 6] + yr[i + 6];
        yr[i + 7] = a * xr[i + 7] + yr[i + 7];
    }
}
