#include <math.h>

double nrm2(long n, const double *x) {
    double max_val = 0.0;
    for (long i = 0; i < n; ++i) {
        double abs_val = fabs(x[i]);
        if (abs_val > max_val) {
            max_val = abs_val;
        }
    }
    if (max_val == 0.0) {
        return 0.0;
    }
    double sum = 0.0;
    for (long i = 0; i < n; ++i) {
        double scaled = x[i] / max_val;
        sum += scaled * scaled;
    }
    return max_val * sqrt(sum);
}
