/*  ni_flattening - flattening limiter for an Euler-FCT scheme.
 *
 *  void ni_flattening(long n, const double *q, double *flat);
 *
 *  q[7*(i+2)+v]  with v = 0 rho, 1 u, 2 v, 3 w, 4 p, 5 gamma, 6 E
 *  for cells i = -2 .. n+1  (n+4 cells, 7 doubles each, cell size 56 bytes)
 *
 *  for i = 0 .. n-1:
 *      d1 = |p[i+1] - p[i-1]|         d2 = |p[i+2] - p[i-2]|
 *      b  = d1 / max(d2, 1e-99)       z  = d1 / (gamma[i] * p[i])
 *      a  = max(0, min(1, (0.85 - b) / 0.10))
 *      f  = 1
 *      if (u[i+1] < u[i]) f = max(a, min(1, (0.75 - z) / 0.50))
 *      flat[i] = min(1, f)
 *
 *  Offsets inside q (absolute byte offsets):
 *      p[j]     = 56*j + 144
 *      u[j]     = 56*j + 120
 *      gamma[j] = 56*j + 152
 *
 *  %rdi = n, %rsi = q, %rdx = flat.
 *  %r8 walks over the array and always points at p[i-2] = q + 56*i + 32, so
 *      p[i-2]   =   0(%r8)      p[i-1]   =  56(%r8)      p[i]  = 112(%r8)
 *      p[i+1]   = 168(%r8)      p[i+2]   = 224(%r8)
 *      u[i]     =  88(%r8)      u[i+1]   = 144(%r8)
 *      gamma[i] = 120(%r8)
 *
 *  A five element pressure window is kept in %xmm0..%xmm4 and rolled one
 *  cell per iteration; u[i], u[i+1] and gamma[i] are re-read each iteration.
 *  The velocity test is branch free.
 */

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:

        testq   %rdi, %rdi               /* n >= 1 anyway, keep it safe      */
        jle     .Ldone

        leaq    32(%rsi), %r8            /* %r8 = &p[i-2] for i = 0          */

        /* constants                                                       */
        movsd   .Lone(%rip),  %xmm12     /* 1.0                             */
        movsd   .Lzero(%rip), %xmm13     /* 0.0                             */
        movsd   .Labs(%rip),  %xmm14     /* 0x7fffffffffffffff (abs mask)   */
        movsd   .Le99(%rip),  %xmm15     /* 1e-99                           */

        /* prime the pressure window and the per cell values for i = 0     */
        movsd     0(%r8), %xmm0          /* p[i-2]                          */
        movsd    56(%r8), %xmm1          /* p[i-1]                          */
        movsd   112(%r8), %xmm2          /* p[i]                            */
        movsd   168(%r8), %xmm3          /* p[i+1]                          */
        movsd   224(%r8), %xmm4          /* p[i+2]                          */
        movsd    88(%r8), %xmm5          /* u[i]                            */
        movsd   144(%r8), %xmm6          /* u[i+1]                          */
        movsd   120(%r8), %xmm7          /* gamma[i]                        */

        .p2align 4
.Lloop:

        /* d1 = |p[i+1] - p[i-1]|                                          */
        movapd  %xmm3, %xmm8             /* copy p[i+1]                     */
        subsd   %xmm1, %xmm8
        andpd   %xmm14, %xmm8            /* xmm8 = d1                       */

        /* d2 = |p[i+2] - p[i-2]|                                          */
        movapd  %xmm4, %xmm9             /* copy p[i+2]                     */
        subsd   %xmm0, %xmm9
        andpd   %xmm14, %xmm9            /* xmm9 = d2                       */

        /* b = d1 / max(d2, 1e-99)                                         */
        maxsd   %xmm15, %xmm9            /* max(d2, 1e-99)                  */
        movapd  %xmm8, %xmm10            /* copy d1                         */
        divsd   %xmm9, %xmm10            /* xmm10 = b                       */

        /* z = d1 / (gamma[i] * p[i])                                      */
        movapd  %xmm2, %xmm9
        mulsd   %xmm7, %xmm9             /* gamma[i] * p[i]                 */
        divsd   %xmm9, %xmm8             /* xmm8 = z                        */

        /* a = max(0, min(1, (0.85 - b) / 0.10))                           */
        movsd   .Lc85(%rip), %xmm9
        subsd   %xmm10, %xmm9            /* 0.85 - b                        */
        divsd   .Lc10(%rip), %xmm9       /* / 0.10                          */
        minsd   %xmm12, %xmm9            /* min(1, .)                       */
        maxsd   %xmm13, %xmm9            /* max(0, .)   -> a                */

        /* g = min(1, (0.75 - z) / 0.50)                                   */
        movsd   .Lc75(%rip), %xmm10
        subsd   %xmm8, %xmm10            /* 0.75 - z                        */
        divsd   .Lc50(%rip), %xmm10      /* / 0.50                          */
        minsd   %xmm12, %xmm10           /* min(1, .)   -> g                */

        /* f = max(a, g)                                                   */
        maxsd   %xmm9, %xmm10            /* xmm10 = f                       */

        /* pick f if u[i+1] < u[i], otherwise 1.0                          */
        movapd  %xmm6, %xmm9             /* u[i+1]                          */
        cmpltsd %xmm5, %xmm9             /* mask = u[i+1] < u[i]            */
        andpd   %xmm9, %xmm10            /* f & mask                        */
        andnpd  %xmm12, %xmm9            /* ~mask & 1.0                     */
        orpd    %xmm9, %xmm10            /* blend                           */

        /* flat[i] = min(1, f)                                             */
        minsd   %xmm12, %xmm10
        movsd   %xmm10, (%rdx)
        addq    $8, %rdx

        /* roll the pressure window, fetch the scalars for the next cell   */
        movapd  %xmm1, %xmm0             /* p[i-1] -> p[i-2]                */
        movapd  %xmm2, %xmm1
        movapd  %xmm3, %xmm2
        movapd  %xmm4, %xmm3
        addq    $56, %r8                 /* next cell                       */
        movsd   224(%r8), %xmm4          /* p[i+3] = p[(i+1)+2]             */
        movsd    88(%r8), %xmm5          /* u[i+1] = u[i] of next cell      */
        movsd   144(%r8), %xmm6          /* u[i+2] = u[i+1] of next cell    */
        movsd   120(%r8), %xmm7          /* gamma[i+1]                      */

        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align 8
.Lzero: .double 0.0
.Lone:  .double 1.0
.Labs:  .quad   0x7fffffffffffffff
.Le99:  .double 1e-99
.Lc85:  .double 0.85
.Lc10:  .double 0.10
.Lc75:  .double 0.75
.Lc50:  .double 0.50

        .section .note.GNU-stack,"",@progbits
