#ifndef DESC_BENCH_H
#define DESC_BENCH_H
/* Copy of kernels/desc/common/bench.h: same setup, checks and timing loop; configurable counters */
#include <stdlib.h>
#include <string.h>

#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif
#include <linux/perf_event.h>
#include <stdint.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

#include "check.h"

#define BENCH_RTOL 1e-8
#define HUGE_PAGE (2UL << 20)
#define MAX_ARRAYS 16
#define MAX_SAMPLES 300
#define MIN_SAMPLES 21
#define MIN_LONG_SAMPLES 5
#define LONG_SAMPLE_NS 5e7
#define MIN_TIMED_NS 3e8
#define BATCH_NS 5e4
#define NCOUNTERS 16

enum { IN, INOUT, OUT, SCRATCH };

static struct {
    const char *name;
    void *data, *pristine, *want;
    size_t bytes;
    int kind, is_long;
} arrays[MAX_ARRAYS];
static int narrays;
static int batchable = 1;
static int checking;
static unsigned long rng = 0x9E3779B97F4A7C15UL;

static void setup(int large);
static void call(int ref);

#define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))

static unsigned long next(void)
{
    unsigned long z = (rng += 0x9E3779B97F4A7C15UL);
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL;
    return z ^ (z >> 31);
}

static long uniform(long lo, long hi)
{
    return lo + (long)(next() % (unsigned long)(hi - lo + 1));
}

static void *place(const char *name, size_t bytes, int kind, int is_long)
{
    size_t offset = GUARD + narrays * 5 * GUARD, total = offset + bytes + GUARD;
    unsigned char *p = mmap(0, total + HUGE_PAGE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (p == MAP_FAILED || narrays == MAX_ARRAYS) {
        printf("{\"status\": \"setup_fail\"}\n");
        exit(2);
    }
    unsigned char *base = (unsigned char *)(((uintptr_t)p + HUGE_PAGE - 1) & ~(HUGE_PAGE - 1));
    madvise(base, total, MADV_HUGEPAGE);
    unsigned char *a = base + offset;
    memset(a - GUARD, GUARD_BYTE, GUARD);
    memset(a + bytes, GUARD_BYTE, GUARD);
    arrays[narrays].name = name;
    arrays[narrays].data = a;
    arrays[narrays].bytes = bytes;
    arrays[narrays].kind = kind;
    arrays[narrays].is_long = is_long;
    narrays++;
    return a;
}

static double *darr(const char *name, long n, int kind)
{
    double *v = place(name, n * sizeof(double), kind, 0);
    for (long i = 0; i < n; i++)
        v[i] = (double)uniform(-1000, 1000) / 100.0;
    return v;
}

static long *larr(const char *name, long n, int kind)
{
    long *v = place(name, n * sizeof(long), kind, 1);
    for (long i = 0; i < n; i++)
        v[i] = uniform(-1000, 1000);
    return v;
}

static void restore(void)
{
    for (int i = 0; i < narrays; i++)
        if (arrays[i].kind != IN)
            memcpy(arrays[i].data, arrays[i].pristine, arrays[i].bytes);
}

static double normwise_error(const double *got, const double *want, long n)
{
    double err = 0, scale = 0;
    for (long i = 0; i < n; i++) {
        double e = fabs(got[i] - want[i]);
        if (!(e <= err))
            err = e;
        if (fabs(want[i]) > scale)
            scale = fabs(want[i]);
    }
    return scale > 0 ? err / scale : err;
}

static double verify(void)
{
    double worst = 0;
    expect_abi();
    for (int i = 0; i < narrays; i++) {
        const char *name = arrays[i].name;
        long n = arrays[i].bytes / 8;
        current_size = name;
        const unsigned char *lo = (const unsigned char *)arrays[i].data - GUARD, *hi = lo + GUARD + arrays[i].bytes;
        for (int g = 0; g < GUARD; g++)
            if (lo[g] != GUARD_BYTE || hi[g] != GUARD_BYTE) {
                fail("write outside the array");
                break;
            }
        if (arrays[i].kind == IN) {
            if (memcmp(arrays[i].data, arrays[i].pristine, arrays[i].bytes))
                fail("input was modified");
        } else if (arrays[i].kind != SCRATCH && arrays[i].is_long) {
            const long *got = arrays[i].data, *want = arrays[i].want;
            long wrong = 0;
            for (long k = 0; k < n; k++)
                wrong += got[k] != want[k];
            if (wrong) {
                fail("%ld/%ld wrong", wrong, n);
                worst = INFINITY;
            }
        } else if (arrays[i].kind != SCRATCH) {
            double e = normwise_error(arrays[i].data, arrays[i].want, n);
            if (!(e <= worst))
                worst = e;
            if (!(e <= BENCH_RTOL))
                fail("normwise error %g", e);
        }
    }
    return worst;
}

static double now(void)
{
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return t.tv_sec * 1e9 + t.tv_nsec;
}

/* Configurable events from the environment, CTR_EVENTS="name=type/config[/cpu],...".
   Without /cpu: a user-mode counter of this thread, all of them in one group (at most 6 on Zen 2).
   With /cpu: a system-wide counter on that cpu (uncore: amd_l3 counts the CCX, amd_df the socket), opened
   alone, kernel and user mode (uncore PMUs cannot filter). NCOUNTERS is the maximum. */
static struct {
    char name[48];
    unsigned type;
    unsigned long config;
    int cpu, fd;
} counters[NCOUNTERS];
static int ncounters, ncore, group_fd = -1, multiplexed, counters_failed;

static void parse_events(void)
{
    const char *s = getenv("CTR_EVENTS");
    while (s && *s && ncounters < NCOUNTERS) {
        char item[128];
        size_t n = strcspn(s, ",");
        snprintf(item, sizeof item, "%.*s", (int)n, s);
        s += n + (s[n] == ',');
        char *eq = strchr(item, '=');
        if (!eq)
            continue;
        *eq = 0;
        snprintf(counters[ncounters].name, sizeof counters[ncounters].name, "%s", item);
        int cpu = -1;
        unsigned type;
        unsigned long config;
        if (sscanf(eq + 1, "%u/%li/%d", &type, (long *)&config, &cpu) < 2)
            continue;
        counters[ncounters].type = type;
        counters[ncounters].config = config;
        counters[ncounters].cpu = cpu;
        counters[ncounters].fd = -1;
        ncounters++;
    }
    /* core events first, so that they form one group */
    for (int i = 0; i < ncounters; i++)
        for (int j = i + 1; j < ncounters; j++)
            if (counters[i].cpu >= 0 && counters[j].cpu < 0) {
                __typeof__(counters[0]) t = counters[i];
                counters[i] = counters[j];
                counters[j] = t;
            }
    for (ncore = 0; ncore < ncounters && counters[ncore].cpu < 0; ncore++)
        ;
}

static void open_counters(void)
{
    parse_events();
    for (int i = 0; i < ncounters; i++) {
        int core = counters[i].cpu < 0;
        struct perf_event_attr pe = {.type = counters[i].type, .size = sizeof pe, .config = counters[i].config,
                                     .exclude_kernel = core, .exclude_hv = core, .disabled = !core || i == 0,
                                     .read_format = PERF_FORMAT_TOTAL_TIME_ENABLED | PERF_FORMAT_TOTAL_TIME_RUNNING |
                                                    (core ? PERF_FORMAT_GROUP : 0)};
        int fd = syscall(SYS_perf_event_open, &pe, core ? 0 : -1, counters[i].cpu, core && i ? group_fd : -1, 0);
        if (fd < 0) {
            fprintf(stderr, "perf_event_open %s failed\n", counters[i].name);
            counters_failed = 1;
            continue;
        }
        counters[i].fd = fd;
        if (core && i == 0)
            group_fd = fd;
    }
    if (group_fd >= 0)
        ioctl(group_fd, PERF_EVENT_IOC_ENABLE, PERF_IOC_FLAG_GROUP);
    for (int i = ncore; i < ncounters; i++)
        if (counters[i].fd >= 0)
            ioctl(counters[i].fd, PERF_EVENT_IOC_ENABLE, 0);
}

static void read_counters(double *v)
{
    for (int i = 0; i < ncounters; i++)
        v[i] = NAN;
    if (group_fd >= 0) {
        struct {
            unsigned long nr, enabled, running, value[NCOUNTERS];
        } g;
        if (read(group_fd, &g, sizeof g) >= (ssize_t)(3 * sizeof(long))) {
            if (g.running != g.enabled)
                multiplexed = 1;
            for (unsigned long i = 0; i < g.nr && i < (unsigned long)ncore; i++)
                v[i] = g.value[i];
        }
    }
    for (int i = ncore; i < ncounters; i++) {
        unsigned long u[3];
        if (counters[i].fd >= 0 && read(counters[i].fd, u, sizeof u) == sizeof u) {
            if (u[1] != u[2])
                multiplexed = 1;
            v[i] = u[0];
        }
    }
}

static int by_value(const void *a, const void *b)
{
    double x = *(const double *)a, y = *(const double *)b;
    return (x > y) - (x < y);
}

static long huge_kb(void)
{
    char line[256];
    long kb = -1;
    FILE *f = fopen("/proc/self/smaps_rollup", "r");
    while (f && fgets(line, sizeof line, f))
        if (sscanf(line, "AnonHugePages: %ld", &kb) == 1)
            break;
    if (f)
        fclose(f);
    return kb;
}

static const char *json_number(double v)
{
    static char buf[32];
    if (!isfinite(v))
        return "null";
    snprintf(buf, sizeof buf, "%g", v);
    return buf;
}

static double sample(int batch, double *count)
{
    double c0[NCOUNTERS], c1[NCOUNTERS];
    restore();
    read_counters(c0);
    double t0 = now();
    for (int b = 0; b < batch; b++)
        call(0);
    double t = now() - t0;
    read_counters(c1);
    for (int i = 0; i < ncounters; i++)
        count[i] = (c1[i] - c0[i]) / batch;
    return t / batch;
}

int main(int argc, char **argv)
{
    if (argc < 2 || argc > 3 || (strcmp(argv[1], "small") && strcmp(argv[1], "large")) ||
        (argc == 3 && strcmp(argv[2], "check"))) {
        fprintf(stderr, "usage: %s small|large [check]\n", argv[0]);
        return 2;
    }
    setup(!strcmp(argv[1], "large"));
    for (int i = 0; i < narrays; i++) {
        arrays[i].pristine = malloc(arrays[i].bytes);
        memcpy(arrays[i].pristine, arrays[i].data, arrays[i].bytes);
    }

    call(1);
    for (int i = 0; i < narrays; i++) {
        arrays[i].want = malloc(arrays[i].bytes);
        memcpy(arrays[i].want, arrays[i].data, arrays[i].bytes);
    }
    restore();
    checking = 1;
    call(0);
    checking = 0;
    double err = verify();
    if (size_failures) {
        printf("{\"status\": \"wrong_large\", \"rel_err\": %s}\n", json_number(err));
        return 0;
    }
    if (argc == 3) {
        printf("{\"status\": \"ok\", \"rel_err\": %s}\n", json_number(err));
        return 0;
    }

    open_counters();

    static double t[MAX_SAMPLES], c[NCOUNTERS][MAX_SAMPLES];
    double count[NCOUNTERS];
    double first = sample(1, count);
    int batch = 1;
    if (batchable && first < BATCH_NS)
        batch = (int)(BATCH_NS / (first > 1 ? first : 1)) + 1;
    if (first < 1e8)
        sample(batch, count);
    multiplexed = 0;

    int n = 0;
    double timed = 0, sum[NCOUNTERS] = {0};
    while (n < MAX_SAMPLES) {
        t[n] = sample(batch, count);
        for (int i = 0; i < ncounters; i++) {
            c[i][n] = count[i];
            sum[i] += count[i];
        }
        timed += t[n] * batch;
        n++;
        if (timed >= MIN_TIMED_NS && (n >= MIN_SAMPLES || (n >= MIN_LONG_SAMPLES && t[0] * batch > LONG_SAMPLE_NS)))
            break;
    }
    double mean_t = timed / batch / n;
    qsort(t, n, sizeof *t, by_value);
    for (int i = 0; i < ncounters; i++)
        qsort(c[i], n, sizeof *c[i], by_value);
    printf("{\"status\": \"ok\", \"rel_err\": %s, \"batch\": %d, \"samples\": %d, \"min_ns\": %.1f, \"med_ns\": %.1f, ",
           json_number(err), batch, n, t[0], t[n / 2]);
    printf("\"mean_ns\": %.1f, \"counters\": {", mean_t);
    for (int i = 0; i < ncounters; i++)
        printf("%s\"%s\": %s", i ? ", " : "", counters[i].name, json_number(multiplexed ? NAN : c[i][n / 2]));
    printf("}, \"means\": {");
    for (int i = 0; i < ncounters; i++)
        printf("%s\"%s\": %s", i ? ", " : "", counters[i].name, json_number(multiplexed ? NAN : sum[i] / n));
    printf("}, \"multiplexed\": %d, \"counters_failed\": %d, \"huge_kb\": %ld}\n", multiplexed, counters_failed,
           huge_kb());
    return 0;
}

#endif
