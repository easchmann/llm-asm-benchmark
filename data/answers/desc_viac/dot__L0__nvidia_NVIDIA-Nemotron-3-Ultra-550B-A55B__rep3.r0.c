double dot(long n, const double *x, const double *y) {
    double s = 0.0;
    long i = 0;

    // Process 4 elements per iteration for better instruction-level parallelism
    for (; i + 3 < n; i += 4) {
        s += x[i] * y[i];
        s += x[i + 1] * y[i + 1];
        s += x[i + 2] * y[i + 2];
        s += x[i + 3] * y[i + 3];
    }

    // Process remaining elements
    for (; i < n; i++) {
        s += x[i] * y[i];
    }

    return s;
}
