In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/2mm/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/2mm/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/2mm/bench.c:29:9: note: in expansion of macro ‘CALL’
   29 |         CALL(mm2, ni, nj, nk, nl, 1.5, -0.75, tmp, A, B, C, D);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/3mm/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/3mm/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/3mm/bench.c:32:9: note: in expansion of macro ‘CALL’
   32 |         CALL(mm3, ni, nj, nk, nl, nm, E, A, B, F, C, D, G);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/atax/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/atax/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/atax/bench.c:24:9: note: in expansion of macro ‘CALL’
   24 |         CALL(atax, m, n, A, x, y, tmp);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/axpy/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/axpy/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/axpy/bench.c:21:9: note: in expansion of macro ‘CALL’
   21 |         CALL(axpy, n, 1.5, x, y);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/bicg/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/bicg/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/bicg/bench.c:25:9: note: in expansion of macro ‘CALL’
   25 |         CALL(bicg, m, n, A, s, q, p, r);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/dot/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/dot/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/dot/bench.c:19:42: note: in expansion of macro ‘CALL’
   19 |     result[0] = ref ? ref_dot(n, x, y) : CALL(dot, n, x, y);
      |                                          ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/gemm/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/gemm/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/gemm/bench.c:24:9: note: in expansion of macro ‘CALL’
   24 |         CALL(gemm, ni, nj, nk, 1.5, -0.75, C, A, B);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/gemver/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/gemver/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/gemver/bench.c:30:9: note: in expansion of macro ‘CALL’
   30 |         CALL(gemver, n, 1.5, -0.75, A, u1, v1, u2, v2, w, x, y, z);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/gesummv/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/gesummv/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/gesummv/bench.c:26:9: note: in expansion of macro ‘CALL’
   26 |         CALL(gesummv, n, 1.5, -0.75, A, B, tmp, x, y);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/heat3d/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/heat3d/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/heat3d/bench.c:22:9: note: in expansion of macro ‘CALL’
   22 |         CALL(heat3d, tsteps, n, A, B);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/histogram/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/histogram/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/histogram/bench.c:23:9: note: in expansion of macro ‘CALL’
   23 |         CALL(histogram, n, data, nbins, hist);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/jacobi1d/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/jacobi1d/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/jacobi1d/bench.c:22:9: note: in expansion of macro ‘CALL’
   22 |         CALL(jacobi1d, tsteps, n, A, B);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/jacobi2d/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/jacobi2d/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/jacobi2d/bench.c:22:9: note: in expansion of macro ‘CALL’
   22 |         CALL(jacobi2d, tsteps, n, A, B);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/lower_bound/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/lower_bound/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/lower_bound/bench.c:28:9: note: in expansion of macro ‘CALL’
   28 |         CALL(lower_bound, n, sorted, q, keys, idx);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/mvt/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/mvt/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/mvt/bench.c:24:9: note: in expansion of macro ‘CALL’
   24 |         CALL(mvt, n, x1, x2, y_1, y_2, A);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/hydro_bench.h:9,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/ni_faceflux/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/ni_faceflux/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/ni_faceflux/bench.c:24:9: note: in expansion of macro ‘CALL’
   24 |         CALL(ni_faceflux, n, q, shock, 1, 1e-30, 1e-12, 1e-12, 0.1, flux);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/hydro_bench.h:9,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/ni_flattening/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/ni_flattening/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/ni_flattening/bench.c:21:9: note: in expansion of macro ‘CALL’
   21 |         CALL(ni_flattening, n, q, flat);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/nrm2/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/nrm2/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/nrm2/bench.c:18:40: note: in expansion of macro ‘CALL’
   18 |     result[0] = ref ? ref_nrm2(n, x) : CALL(nrm2, n, x);
      |                                        ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/popcount/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/popcount/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/popcount/bench.c:24:9: note: in expansion of macro ‘CALL’
   24 |         CALL(popcount, n, a, counts);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/prefix_sum/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/prefix_sum/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/prefix_sum/bench.c:23:9: note: in expansion of macro ‘CALL’
   23 |         CALL(prefix_sum, n, a, out);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/scal/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/scal/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/scal/bench.c:20:9: note: in expansion of macro ‘CALL’
   20 |         CALL(scal, n, 1.5, x);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/sort8/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/sort8/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/sort8/bench.c:23:9: note: in expansion of macro ‘CALL’
   23 |         CALL(sort8, n, a);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/hydro_bench.h:9,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_cfldt/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_cfldt/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_cfldt/bench.c:18:61: note: in expansion of macro ‘CALL’
   18 |     result[0] = ref ? ref_spark_cfldt(n, q, 1.0 / n, 0.8) : CALL(spark_cfldt, n, q, 1.0 / n, 0.8);
      |                                                             ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/hydro_bench.h:9,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_faceflux/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_faceflux/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_faceflux/bench.c:24:9: note: in expansion of macro ‘CALL’
   24 |         CALL(spark_faceflux, n, q, shock, 1, 1e-30, 1e-12, 1e-12, 0.1, flux);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/hydro_bench.h:9,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_flattening/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_flattening/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_flattening/bench.c:21:9: note: in expansion of macro ‘CALL’
   21 |         CALL(spark_flattening, n, q, flat);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/hydro_bench.h:9,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_riemann/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_riemann/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_riemann/bench.c:25:9: note: in expansion of macro ‘CALL’
   25 |         CALL(spark_riemann, n, qm, qp, shock, 1, 1e-30, flux);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/hydro_bench.h:9,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_rkupdate/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_rkupdate/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_rkupdate/bench.c:38:9: note: in expansion of macro ‘CALL’
   38 |         CALL(spark_rkupdate, n, s0, s, flux, dt, dx, 0.75, 0.25, 0.25, 1e-12, 1e-10);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/hydro_bench.h:9,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_shockdetect/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_shockdetect/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_shockdetect/bench.c:21:9: note: in expansion of macro ‘CALL’
   21 |         CALL(spark_shockdetect, n, q, 1e-30, shock);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/hydro_bench.h:9,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_weno/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_weno/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spark_weno/bench.c:27:9: note: in expansion of macro ‘CALL’
   27 |         CALL(spark_weno, n, q, flat, 1e-12, 1e-12, qm, qp);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/spmv/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spmv/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/spmv/bench.c:34:9: note: in expansion of macro ‘CALL’
   34 |         CALL(spmv, nrows, ncols, rowptr, col, val, x, y);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/syrk/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/syrk/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/syrk/bench.c:22:9: note: in expansion of macro ‘CALL’
   22 |         CALL(syrk, n, m, 1.5, -0.75, C, A);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/trmm/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/trmm/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/trmm/bench.c:23:9: note: in expansion of macro ‘CALL’
   23 |         CALL(trmm, m, n, 1.5, A, B);
      |         ^~~~
In file included from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:15,
                 from /home/elena.aschmann/llm-asm-newmodels/kernels/desc/trmv/bench.c:1:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/trmv/bench.c: In function ‘call’:
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/check.h:61:54: warning: function called through a non-compatible type
   61 | #define ABI_CALL(f, ...) (abi_target = (void *)(f), ((__typeof__(&f))(void *)abi_tramp)(__VA_ARGS__))
      |                                                     ~^~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/common/bench.h:44:34: note: in expansion of macro ‘ABI_CALL’
   44 | #define CALL(f, ...) (checking ? ABI_CALL(f, __VA_ARGS__) : f(__VA_ARGS__))
      |                                  ^~~~~~~~
/home/elena.aschmann/llm-asm-newmodels/kernels/desc/trmv/bench.c:22:9: note: in expansion of macro ‘CALL’
   22 |         CALL(trmv, n, L, x, y);
      |         ^~~~
| kernel | program | small | large |
|---|---|---|---|
| 2mm | gcc-O2-v3 | ok | ok |
| 2mm | gcc-O2-scalar | ok | ok |
| 2mm | gcc-O3-native | ok | ok |
| 2mm | gcc-O3-native-fastmath | ok | ok |
| 2mm | clang-O3-native | ok | ok |
| 2mm | hand | ok | ok |
| 2mm | mutant C_from_B_stack_slot | wrong_large | wrong_large |
| 2mm | mutant skip_beta_scaling | wrong_large | wrong_large |
| 3mm | gcc-O2-v3 | ok | ok |
| 3mm | gcc-O2-scalar | ok | ok |
| 3mm | gcc-O3-native | ok | ok |
| 3mm | gcc-O3-native-fastmath | ok | ok |
| 3mm | clang-O3-native | ok | ok |
| 3mm | hand | ok | ok |
| 3mm | mutant D_from_C_stack_slot | wrong_large | wrong_large |
| 3mm | mutant E_not_zeroed | wrong_large | wrong_large |
| atax | gcc-O2-v3 | ok | ok |
| atax | gcc-O2-scalar | ok | ok |
| atax | gcc-O3-native | ok | ok |
| atax | gcc-O3-native-fastmath | ok | ok |
| atax | clang-O3-native | ok | ok |
| atax | hand | ok | ok |
| atax | mutant hardcoded_stride | wrong_large | wrong_large |
| atax | mutant modifies_input | wrong_large | wrong_large |
| atax | mutant no_zero_y | wrong_large | wrong_large |
| atax | mutant oob_write | wrong_large | wrong_large |
| axpy | gcc-O2-v3 | ok | ok |
| axpy | gcc-O2-scalar | ok | ok |
| axpy | gcc-O3-native | ok | ok |
| axpy | gcc-O3-native-fastmath | ok | ok |
| axpy | clang-O3-native | ok | ok |
| axpy | hand | ok | ok |
| axpy | mutant clobbers_rbx | wrong_large | wrong_large |
| bicg | gcc-O2-v3 | ok | ok |
| bicg | gcc-O2-scalar | ok | ok |
| bicg | gcc-O3-native | ok | ok |
| bicg | gcc-O3-native-fastmath | ok | ok |
| bicg | clang-O3-native | ok | ok |
| bicg | hand | ok | ok |
| dot | gcc-O2-v3 | ok | ok |
| dot | gcc-O2-scalar | ok | ok |
| dot | gcc-O3-native | ok | ok |
| dot | gcc-O3-native-fastmath | ok | ok |
| dot | clang-O3-native | ok | ok |
| dot | hand | ok | ok |
| dot | mutant clobbers_r12 | wrong_large | wrong_large |
| dot | mutant result_not_in_xmm0 | wrong_large | wrong_large |
| gemm | gcc-O2-v3 | ok | ok |
| gemm | gcc-O2-scalar | ok | ok |
| gemm | gcc-O3-native | ok | ok |
| gemm | gcc-O3-native-fastmath | ok | ok |
| gemm | clang-O3-native | ok | ok |
| gemm | hand | ok | ok |
| gemm | mutant A_row_stride_nj | wrong_large | wrong_large |
| gemm | mutant skip_beta_scaling | wrong_large | wrong_large |
| gemver | gcc-O2-v3 | ok | ok |
| gemver | gcc-O2-scalar | ok | ok |
| gemver | gcc-O3-native | ok | ok |
| gemver | gcc-O3-native-fastmath | ok | ok |
| gemver | clang-O3-native | ok | ok |
| gemver | hand | ok | ok |
| gemver | mutant skip_add_z | wrong_large | wrong_large |
| gemver | mutant y_from_z_stack_slot | wrong_large | wrong_large |
| gesummv | gcc-O2-v3 | ok | ok |
| gesummv | gcc-O2-scalar | ok | ok |
| gesummv | gcc-O3-native | ok | ok |
| gesummv | gcc-O3-native-fastmath | ok | ok |
| gesummv | clang-O3-native | ok | ok |
| gesummv | hand | ok | ok |
| gesummv | mutant tmp_not_zeroed | wrong_large | wrong_large |
| heat3d | gcc-O2-v3 | ok | ok |
| heat3d | gcc-O2-scalar | ok | ok |
| heat3d | gcc-O3-native | ok | ok |
| heat3d | gcc-O3-native-fastmath | ok | ok |
| heat3d | clang-O3-native | ok | ok |
| heat3d | hand | ok | ok |
| heat3d | mutant missing_centre_term | wrong_large | wrong_large |
| histogram | gcc-O2-v3 | ok | ok |
| histogram | gcc-O2-scalar | ok | ok |
| histogram | gcc-O3-native | ok | ok |
| histogram | gcc-O3-native-fastmath | ok | ok |
| histogram | clang-O3-native | ok | ok |
| histogram | hand | ok | ok |
| histogram | mutant hist_not_zeroed | wrong_large | wrong_large |
| jacobi1d | gcc-O2-v3 | ok | ok |
| jacobi1d | gcc-O2-scalar | ok | ok |
| jacobi1d | gcc-O3-native | ok | ok |
| jacobi1d | gcc-O3-native-fastmath | ok | ok |
| jacobi1d | clang-O3-native | ok | ok |
| jacobi1d | hand | ok | ok |
| jacobi1d | mutant writes_boundary | wrong_large | wrong_large |
| jacobi2d | gcc-O2-v3 | ok | ok |
| jacobi2d | gcc-O2-scalar | ok | ok |
| jacobi2d | gcc-O3-native | ok | ok |
| jacobi2d | gcc-O3-native-fastmath | ok | ok |
| jacobi2d | clang-O3-native | ok | ok |
| jacobi2d | hand | ok | ok |
| jacobi2d | mutant missing_neighbour | wrong_large | wrong_large |
| lower_bound | gcc-O2-v3 | ok | ok |
| lower_bound | gcc-O2-scalar | ok | ok |
| lower_bound | gcc-O3-native | ok | ok |
| lower_bound | gcc-O3-native-fastmath | ok | ok |
| lower_bound | clang-O3-native | ok | ok |
| lower_bound | hand | ok | ok |
| lower_bound | mutant upper_bound | wrong_large | wrong_large |
| mvt | gcc-O2-v3 | ok | ok |
| mvt | gcc-O2-scalar | ok | ok |
| mvt | gcc-O3-native | ok | ok |
| mvt | gcc-O3-native-fastmath | ok | ok |
| mvt | clang-O3-native | ok | ok |
| mvt | hand | ok | ok |
| ni_faceflux | gcc-O2-v3 | ok | ok |
| ni_faceflux | gcc-O2-scalar | ok | ok |
| ni_faceflux | gcc-O3-native | ok | ok |
| ni_faceflux | gcc-O3-native-fastmath | ok | ok |
| ni_faceflux | clang-O3-native | ok | ok |
| ni_faceflux | hand | ok | ok |
| ni_faceflux | fortran-ni | ok | ok |
| ni_faceflux | fortran-ni-asis | ok | ok |
| ni_faceflux | mutant centred_compression_test | wrong_large | wrong_large |
| ni_faceflux | mutant modifies_input | wrong_large | wrong_large |
| ni_faceflux | mutant no_density_floor | ok | ok | not caught, expected: the density floor (1e-12) is never reached
| ni_faceflux | mutant no_hlle_path | wrong_large | wrong_large |
| ni_faceflux | mutant no_monotonicity_reset | wrong_large | wrong_large |
| ni_faceflux | mutant viscosity_sign_flipped | wrong_large | wrong_large |
| ni_faceflux | mutant wrong_guard_offset | wrong_large | wrong_large |
| ni_flattening | gcc-O2-v3 | ok | ok |
| ni_flattening | gcc-O2-scalar | ok | ok |
| ni_flattening | gcc-O3-native | ok | ok |
| ni_flattening | gcc-O3-native-fastmath | ok | ok |
| ni_flattening | clang-O3-native | ok | ok |
| ni_flattening | hand | ok | ok |
| ni_flattening | fortran-ni | ok | ok |
| ni_flattening | fortran-ni-asis | ok | ok |
| ni_flattening | mutant centred_compression_test | wrong_large | wrong_large |
| ni_flattening | mutant clobbers_rbx | wrong_large | wrong_large |
| ni_flattening | mutant missing_zero_clamp | wrong_large | wrong_large |
| ni_flattening | mutant one_sided_wide_difference | ok | wrong_large |
| ni_flattening | mutant wrong_constant | ok | ok | not caught, expected: no cell falls in the steepness band where the constant matters
| ni_flattening | mutant wrong_guard_offset | wrong_large | wrong_large |
| nrm2 | gcc-O2-v3 | ok | ok |
| nrm2 | gcc-O2-scalar | ok | ok |
| nrm2 | gcc-O3-native | ok | ok |
| nrm2 | gcc-O3-native-fastmath | ok | ok |
| nrm2 | clang-O3-native | ok | ok |
| nrm2 | hand | ok | ok |
| nrm2 | mutant missing_sqrt | wrong_large | wrong_large |
| popcount | gcc-O2-v3 | ok | ok |
| popcount | gcc-O2-scalar | ok | ok |
| popcount | gcc-O3-native | ok | ok |
| popcount | gcc-O3-native-fastmath | ok | ok |
| popcount | clang-O3-native | ok | ok |
| popcount | hand | ok | ok |
| popcount | mutant low_32_bits_only | wrong_large | wrong_large |
| prefix_sum | gcc-O2-v3 | ok | ok |
| prefix_sum | gcc-O2-scalar | ok | ok |
| prefix_sum | gcc-O3-native | ok | ok |
| prefix_sum | gcc-O3-native-fastmath | ok | ok |
| prefix_sum | clang-O3-native | ok | ok |
| prefix_sum | hand | ok | ok |
| prefix_sum | mutant exclusive_scan | wrong_large | wrong_large |
| scal | gcc-O2-v3 | ok | ok |
| scal | gcc-O2-scalar | ok | ok |
| scal | gcc-O3-native | ok | ok |
| scal | gcc-O3-native-fastmath | ok | ok |
| scal | clang-O3-native | ok | ok |
| scal | hand | ok | ok |
| scal | mutant one_past_end | wrong_large | wrong_large |
| sort8 | gcc-O2-v3 | ok | ok |
| sort8 | gcc-O2-scalar | ok | ok |
| sort8 | gcc-O3-native | ok | ok |
| sort8 | gcc-O3-native-fastmath | ok | ok |
| sort8 | clang-O3-native | ok | ok |
| sort8 | hand | ok | ok |
| sort8 | mutant missing_comparator | wrong_large | wrong_large |
| spark_cfldt | gcc-O2-v3 | ok | ok |
| spark_cfldt | gcc-O2-scalar | ok | ok |
| spark_cfldt | gcc-O3-native | ok | ok |
| spark_cfldt | gcc-O3-native-fastmath | ok | ok |
| spark_cfldt | clang-O3-native | ok | ok |
| spark_cfldt | hand | ok | ok |
| spark_cfldt | fortran-spark | ok | ok |
| spark_cfldt | fortran-spark-asis | ok | ok |
| spark_cfldt | fortran-ni | ok | ok |
| spark_cfldt | fortran-ni-asis | ok | ok |
| spark_cfldt | mutant clobbers_rbx | wrong_large | wrong_large |
| spark_cfldt | mutant first_cell_skipped | ok | ok | not caught, expected: the largest signal speed is not in cell 0
| spark_cfldt | mutant no_dbl_max_for_zero | ok | ok | not caught, expected: needs a pencil at rest with zero sound speed
| spark_cfldt | mutant rate_times_dx | wrong_large | wrong_large |
| spark_cfldt | mutant signed_velocity | wrong_large | ok | not caught, expected: the largest |u| is positive at the large size (caught at the small size)
| spark_cfldt | mutant sound_speed_without_gamma | wrong_large | wrong_large |
| spark_faceflux | gcc-O2-v3 | ok | ok |
| spark_faceflux | gcc-O2-scalar | ok | ok |
| spark_faceflux | gcc-O3-native | ok | ok |
| spark_faceflux | gcc-O3-native-fastmath | ok | ok |
| spark_faceflux | clang-O3-native | ok | ok |
| spark_faceflux | hand | ok | ok |
| spark_faceflux | fortran-spark | ok | ok |
| spark_faceflux | fortran-spark-asis | ok | ok |
| spark_faceflux | mutant face_states_swapped | wrong_large | wrong_large |
| spark_faceflux | mutant modifies_input | wrong_large | wrong_large |
| spark_faceflux | mutant no_flattening | wrong_large | wrong_large |
| spark_faceflux | mutant no_hlle_path | wrong_large | wrong_large |
| spark_faceflux | mutant no_monotonicity_reset | wrong_large | wrong_large |
| spark_faceflux | mutant no_viscosity | wrong_large | wrong_large |
| spark_faceflux | mutant wrong_guard_offset | wrong_large | wrong_large |
| spark_flattening | gcc-O2-v3 | ok | ok |
| spark_flattening | gcc-O2-scalar | ok | ok |
| spark_flattening | gcc-O3-native | ok | ok |
| spark_flattening | gcc-O3-native-fastmath | ok | ok |
| spark_flattening | clang-O3-native | ok | ok |
| spark_flattening | hand | ok | ok |
| spark_flattening | fortran-spark | ok | ok |
| spark_flattening | fortran-spark-asis | ok | ok |
| spark_flattening | mutant clobbers_rbx | wrong_large | wrong_large |
| spark_flattening | mutant compression_test_reversed | wrong_large | wrong_large |
| spark_flattening | mutant no_neighbour_min | wrong_large | wrong_large |
| spark_flattening | mutant wrong_constant | ok | wrong_large |
| spark_flattening | mutant wrong_guard_offset | wrong_large | wrong_large |
| spark_flattening | mutant z_without_gamma | wrong_large | wrong_large |
| spark_riemann | gcc-O2-v3 | ok | ok |
| spark_riemann | gcc-O2-scalar | ok | ok |
| spark_riemann | gcc-O3-native | ok | ok |
| spark_riemann | gcc-O3-native-fastmath | ok | ok |
| spark_riemann | clang-O3-native | ok | ok |
| spark_riemann | hand | ok | ok |
| spark_riemann | fortran-spark | ok | ok |
| spark_riemann | fortran-spark-asis | ok | ok |
| spark_riemann | fortran-ni | ok | ok |
| spark_riemann | fortran-ni-asis | ok | ok |
| spark_riemann | mutant energy_flux_without_pressure | wrong_large | wrong_large |
| spark_riemann | mutant energy_without_half | wrong_large | wrong_large |
| spark_riemann | mutant left_state_from_wrong_cell | wrong_large | wrong_large |
| spark_riemann | mutant modifies_input | wrong_large | wrong_large |
| spark_riemann | mutant no_hlle_path | wrong_large | wrong_large |
| spark_riemann | mutant one_sided_shock_flag | wrong_large | wrong_large |
| spark_riemann | mutant vacuum_faces_not_zeroed | ok | ok | not caught, expected: no near-vacuum faces
| spark_rkupdate | gcc-O2-v3 | ok | ok |
| spark_rkupdate | gcc-O2-scalar | ok | ok |
| spark_rkupdate | gcc-O3-native | ok | ok |
| spark_rkupdate | gcc-O3-native-fastmath | ok | ok |
| spark_rkupdate | clang-O3-native | ok | ok |
| spark_rkupdate | hand | ok | ok |
| spark_rkupdate | fortran-spark | ok | ok |
| spark_rkupdate | fortran-spark-asis | ok | ok |
| spark_rkupdate | fortran-ni | ok | ok |
| spark_rkupdate | fortran-ni-asis | ok | ok |
| spark_rkupdate | mutant c1_c2_swapped | wrong_large | wrong_large |
| spark_rkupdate | mutant clobbers_rbp | wrong_large | wrong_large |
| spark_rkupdate | mutant flux_sign_flipped | wrong_large | wrong_large |
| spark_rkupdate | mutant kinetic_energy_without_half | wrong_large | wrong_large |
| spark_rkupdate | mutant no_eint_floor | wrong_large | wrong_large |
| spark_rkupdate | mutant right_face_offset | wrong_large | wrong_large |
| spark_shockdetect | gcc-O2-v3 | ok | ok |
| spark_shockdetect | gcc-O2-scalar | ok | ok |
| spark_shockdetect | gcc-O3-native | ok | ok |
| spark_shockdetect | gcc-O3-native-fastmath | ok | ok |
| spark_shockdetect | clang-O3-native | ok | ok |
| spark_shockdetect | hand | ok | ok |
| spark_shockdetect | fortran-spark | ok | ok |
| spark_shockdetect | fortran-spark-asis | ok | ok |
| spark_shockdetect | fortran-ni | ok | ok |
| spark_shockdetect | fortran-ni-asis | ok | ok |
| spark_shockdetect | mutant centre_only_minimum | wrong_large | wrong_large |
| spark_shockdetect | mutant clobbers_rbx | wrong_large | wrong_large |
| spark_shockdetect | mutant no_density_guard | ok | ok | not caught, expected: the density guard (tiny = 1e-30) is never active
| spark_shockdetect | mutant pressure_test_without_half | wrong_large | wrong_large |
| spark_shockdetect | mutant wrong_guard_offset | wrong_large | wrong_large |
| spark_weno | gcc-O2-v3 | ok | ok |
| spark_weno | gcc-O2-scalar | ok | ok |
| spark_weno | gcc-O3-native | ok | ok |
| spark_weno | gcc-O3-native-fastmath | ok | ok |
| spark_weno | clang-O3-native | ok | ok |
| spark_weno | hand | ok | ok |
| spark_weno | fortran-spark | ok | ok |
| spark_weno | fortran-spark-asis | ok | ok |
| spark_weno | fortran-ni | ok | ok |
| spark_weno | fortran-ni-asis | ok | ok |
| spark_weno | mutant clobbers_rbx | wrong_large | wrong_large |
| spark_weno | mutant no_extremum_check | wrong_large | wrong_large |
| spark_weno | mutant no_pressure_floor | ok | wrong_large |
| spark_weno | mutant plus_face_uses_minus_weights | wrong_large | wrong_large |
| spark_weno | mutant wrong_guard_offset | wrong_large | wrong_large |
| spark_weno | mutant wrong_stencil_offset | wrong_large | wrong_large |
| spmv | gcc-O2-v3 | ok | ok |
| spmv | gcc-O2-scalar | ok | ok |
| spmv | gcc-O3-native | ok | ok |
| spmv | gcc-O3-native-fastmath | ok | ok |
| spmv | clang-O3-native | ok | ok |
| spmv | hand | ok | ok |
| spmv | mutant x_indexed_by_k | wrong_large | wrong_large |
| spmv | mutant y_wrong_stack_slot | crash | crash |
| syrk | gcc-O2-v3 | ok | ok |
| syrk | gcc-O2-scalar | ok | ok |
| syrk | gcc-O3-native | ok | ok |
| syrk | gcc-O3-native-fastmath | ok | ok |
| syrk | clang-O3-native | ok | ok |
| syrk | hand | ok | ok |
| syrk | mutant diagonal_not_scaled | wrong_large | wrong_large |
| trmm | gcc-O2-v3 | ok | ok |
| trmm | gcc-O2-scalar | ok | ok |
| trmm | gcc-O3-native | ok | ok |
| trmm | gcc-O3-native-fastmath | ok | ok |
| trmm | clang-O3-native | ok | ok |
| trmm | hand | ok | ok |
| trmm | mutant missing_alpha | wrong_large | wrong_large |
| trmv | gcc-O2-v3 | ok | ok |
| trmv | gcc-O2-scalar | ok | ok |
| trmv | gcc-O3-native | ok | ok |
| trmv | gcc-O3-native-fastmath | ok | ok |
| trmv | clang-O3-native | ok | ok |
| trmv | hand | ok | ok |
| trmv | mutant diagonal_skipped | wrong_large | wrong_large |

all good
