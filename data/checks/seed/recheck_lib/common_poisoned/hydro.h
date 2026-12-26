#ifndef DESC_HYDRO_H
#define DESC_HYDRO_H

/* Inputs for the hydro kernels (1D pencils of a compressible-flow solver).
 * A cell holds 7 primitives: density, x/y/z velocity, pressure, adiabatic index,
 * internal energy per volume.  States are physical: density, pressure and the energy
 * are positive, the adiabatic index lies in [1.2, 5/3].  Scenarios:
 *   smooth      sine waves in every variable
 *   tube        2-4 constant pieces (pressure exact per piece, density and velocity with 1% noise)
 *   shock       converging pieces with large pressure jumps
 *   supersonic  pieces with a sound speed below 1.3 drifting at 3-5 to the right in the left half
 *               of the pencil and to the left in the right half
 *   noise       independent random states in every cell
 *   vortex      a pencil through a vortex: Gaussian swirl in the transverse velocities with a
 *               pressure and density dip
 *   contact     equal pressure and velocity, a jump in density
 *   sod         rho, p = 1, 1 | 0.125, 0.1, each scaled by up to 5%, at rest
 *   nearfloor   one piece with density and pressure 1e-7..1e-5 next to ordinary states
 * Velocities in the contact and sod jumps carry 1e-3 noise so that no comparison sits on a tie.
 *
 * Inputs are ill-conditioned when perturbing every input value by a relative 1e-10
 * moves the result by more than 1e-7|b| + 1e-9 (100 times the test tolerance): a branch
 * decision sits within 1e-10 of its threshold, or a cancellation amplifies input changes
 * more than about 1000 times.  Below that, the rounding differences of any correct
 * implementation stay far inside the test tolerance.  Drivers regenerate ill-conditioned
 * inputs with the next seed; compile with -DREGEN_REPORT to print how often that happens. */

#include "check_int.h"

enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };
enum { SMOOTH, TUBE, STRONG, SUPERSONIC, NOISE, VORTEX, CONTACT, SOD, NEARFLOOR, NSCENARIOS };
static const char *SCENARIO[NSCENARIOS] = {"smooth", "tube", "shock", "supersonic", "noise",
                                           "vortex", "contact", "sod", "nearfloor"};

static double unif(unsigned *seed, double a, double b)
{
    return a + (b - a) * (rand_r(seed) / (RAND_MAX + 1.0));
}

static double logunif(unsigned *seed, double a, double b)
{
    return exp(unif(seed, log(a), log(b)));
}

/* random state s = (rho, u, v, w, p, gamma) */
static void random_state(double *s, unsigned *seed)
{
    s[0] = logunif(seed, 0.1, 10);
    s[1] = unif(seed, -1.5, 1.5);
    s[2] = unif(seed, -1, 1);
    s[3] = unif(seed, -1, 1);
    s[4] = logunif(seed, 0.1, 10);
    s[5] = unif(seed, 1.2, 5.0 / 3.0);
}

/* m cells of 7 primitives, q[7*c+v] for c = 0..m-1. */
static void hydro_state(double *q, long m, int scenario, unsigned *seed)
{
    double piece[4][6], amp[6], phase[6], wave[6];
    long cut[4] = {0};
    int pieces = scenario == CONTACT || scenario == SOD ? 2 : 2 + rand_r(seed) % 3;
    double drift = scenario == SUPERSONIC ? unif(seed, 3, 5) : 0;
    for (int k = 0; k < pieces; k++) {
        random_state(piece[k], seed);
        if (k)
            cut[k] = (long)(unif(seed, 0, 1) * m);
        if (scenario == SUPERSONIC) { /* sound speed below about 1.3 */
            piece[k][0] = logunif(seed, 1, 10);
            piece[k][4] = logunif(seed, 0.1, 1);
        } else if (scenario == STRONG) {
            piece[k][1] = 2.0 - 4.0 * k / pieces + unif(seed, -0.2, 0.2);
            piece[k][4] = k % 2 ? logunif(seed, 0.01, 0.1) : logunif(seed, 1, 10);
        } else if (scenario == CONTACT && k) {
            for (int v = 1; v < 6; v++)
                piece[k][v] = piece[0][v];
        } else if (scenario == SOD) {
            piece[k][0] = (k ? 0.125 : 1.0) * unif(seed, 0.95, 1.05);
            piece[k][1] = piece[k][2] = piece[k][3] = 0;
            piece[k][4] = (k ? 0.1 : 1.0) * unif(seed, 0.95, 1.05);
            piece[k][5] = k ? piece[0][5] : piece[k][5];
        } else if (scenario == NEARFLOOR && k == 1) {
            piece[k][0] = logunif(seed, 1e-7, 1e-5);
            piece[k][4] = piece[k][0] * logunif(seed, 0.5, 2);
        }
    }
    if (scenario == CONTACT || scenario == SOD)
        cut[1] = (long)(unif(seed, 0.3, 0.7) * m);
    for (int v = 0; v < 6; v++) {
        amp[v] = unif(seed, 0.05, 0.3);
        phase[v] = unif(seed, 0, 6.283185307179586);
        wave[v] = 1 + rand_r(seed) % 3;
    }
    for (long c = 0; c < m; c++) {
        double x = (double)c / m, s[6], *b = piece[0];
        if (scenario == SMOOTH) {
            for (int v = 0; v < 6; v++) {
                double w = sin(6.283185307179586 * wave[v] * x + phase[v]);
                s[v] = v == 0 || v == 4 ? b[v] * (1 + amp[v] * w) : v == 5 ? b[v] + 0.1 * amp[v] * w : b[v] + amp[v] * w;
            }
        } else if (scenario == VORTEX) {
            double r = (x - 0.5) / 0.15, g = exp(0.5 * (1 - r * r));
            s[0] = b[0] * (1 - 0.1 * g * g);
            s[1] = 0.1 * b[1];
            s[2] = 3 * amp[2] * r * g;
            s[3] = 0.2 * amp[3] * g;
            s[4] = b[4] * (1 - 0.2 * g * g);
            s[5] = b[5];
        } else if (scenario == NOISE) {
            random_state(s, seed);
        } else {
            int k = 0;
            for (int t = 1; t < pieces; t++)
                if (c >= cut[t])
                    k = t;
            for (int v = 0; v < 6; v++)
                s[v] = piece[k][v];
            int jump = scenario == CONTACT || scenario == SOD;
            s[0] *= 1 + unif(seed, -0.01, 0.01);
            if (scenario != TUBE && !jump)
                s[4] *= 1 + unif(seed, -0.01, 0.01);
            s[1] += jump ? unif(seed, -1e-3, 1e-3) : unif(seed, -0.01, 0.01);
        }
        double *cell = q + 7 * c;
        cell[DENS] = s[0];
        cell[VELX] = s[1] + (2 * c < m ? drift : -drift);
        cell[VELY] = s[2];
        cell[VELZ] = s[3];
        cell[PRES] = s[4];
        cell[GAMC] = s[5];
        cell[RHOE] = s[4] / (s[5] - 1) * (1 + unif(seed, -0.1, 0.1));
    }
}

static double hydro_min(const double *q, long m, int v)
{
    double x = q[v];
    for (long c = 1; c < m; c++)
        if (q[7 * c + v] < x)
            x = q[7 * c + v];
    return x;
}

/* Copy of x with every value scaled by 1 + 1e-10 u, u uniform in [-1, 1]. */
static double *perturbed(const double *x, long n, unsigned *seed)
{
    double *p = vec(n);
    for (long i = 0; i < n; i++)
        p[i] = x[i] * (1 + 1e-10 * unif(seed, -1, 1));
    return p;
}

static int stable(const double *a, const double *b, long n)
{
    for (long i = 0; i < n; i++)
        if (!(fabs(a[i] - b[i]) <= 100 * (RTOL * fabs(b[i])) + 1000 * ATOL))
            return 0;
    return 1;
}

static int same_flags(const long *a, const long *b, long n)
{
    return !memcmp(a, b, n * sizeof *a);
}

#define MAX_REGEN 100

/* regen: seeds rejected before a well-conditioned input was found (ok) or MAX_REGEN reached */
static void report_regen(const char *label, int regen, int ok)
{
#ifdef REGEN_REPORT
    printf("regen %s %d\n", label, regen);
#else
    (void)label;
#endif
    if (!ok)
        fail("no well-conditioned input in %d seeds", regen + 1);
}

#endif
