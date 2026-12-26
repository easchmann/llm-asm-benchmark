/*  ni_flattening - flattening limiter for an Euler-FCT scheme.
 *
 *  void ni_flattening(long n, const double *q, double *flat);
 *
 *  q[i][v] = q[7*(i+2)+v]  with v = 0..6 = rho, u, v, w, p, gamma, E
 *  for i = -2 .. n+1   (n+4 cells in total)
 *
 *  for i = 0 .. n-1:
 *      d1 = |p[i+1]-p[i-1]|        d2 = |p[i+2]-p[i-2]|
 *      b  = d1 / max(d2, 1e-99)    z  = d1 / (gamma[i]*p[i])
 *      a  = max(0, min(1, (0.85-b)/0.10))
 *      f  = 1
 *      if (u[i+1] < u[i]) f = max(a, min(1, (0.75-z)/0.50))
 *      flat[i] = min(1, f)
 *
 *  SSE2 only, leaf function, System V AMD64 ABI.
 *
 *  %rdi = n, %rsi = q, %rdx = flat
 *
 *  A five element window of pressures p[i-2..i+2] is kept in
 *  %xmm0..%xmm4 and rolled by one cell per iteration (three cells are
 *  already loaded for the next pass), velocities and gamma are re-read
 *  every iteration.  The velocity test is done branch free so that no
 *  mispredictions occur for randomly converging/diverging cells.
 *
 *  p[j] lives at q + 56*j + 144,  u[j] at q + 56*j + 120,
 *  gamma[j] at q + 56*j + 136  (56 = 7 doubles per cell).
 *  %r8 points at p[i-2] = q + 56*i + 32, hence
 *      p[i-2] =   0(%r8)   p[i-1] =  56(%r8)   p[i]   = 112(%r8)
 *      p[i+1] = 168(%r8)   p[i+2] = 224(%r8)
 *      u[i]   =  88(%r8)   u[i+1] = 144(%r8)   gamma[i]= 104(%r8)
 */

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:

        testq   %rdi, %rdi               /* n >= 1 in practice          */
        jle     .Ldone

        leaq    32(%rsi), %r8            /* &p[-2] for cell i = 0       */

        /* constants held in registers                                 */
        movsd   .Lone(%rip),  %xmm12     /* 1.0                         */
        movsd   .Lzero(%rip), %xmm13     /* 0.0                         */
        movsd   .Labs(%rip),  %xmm14     /* 0x7fffffffffffffff (|.|)    */
        movsd   .Le99(%rip),  %xmm15     /* 1e-99                       */

        /* prime the pressure window and the cell scalars for i = 0    */
        movsd     0(%r8), %xmm0          /* p[i-2]                      */
        movsd    56(%r8), %xmm1          /* p[i-1]                      */
        movsd   112(%r8), %xmm2          /* p[i]                        */
        movsd   168(%r8), %xmm3          /* p[i+1]                      */
        movsd   224(%r8), %xmm4          /* p[i+2]                      */
        movsd    88(%r8), %xmm5          /* u[i]                        */
        movsd   144(%r8), %xmm6          /* u[i+1]                      */
        movsd   104(%r8), %xmm7          /* gamma[i]                    */

        .p2align 4
.Lloop:

        /* d1 = |p[i+1] - p[i-1]|                                      */
        movapd  %xmm3, %xmm8             /* copy p[i+1]                 */
        subsd   %xmm1, %xmm8
        andpd   %xmm14, %xmm8            /* xmm8 = d1                   */

        /* d2 = |p[i+2] - p[i-2]|                                      */
        movapd  %xmm4, %xmm9             /* copy p[i+2]                 */
        subsd   %xmm0, %xmm9
        andpd   %xmm14, %xmm9            /* xmm9 = d2                   */

        /* b = d1 / max(d2, 1e-99)                                     */
        maxsd   %xmm15, %xmm9            /* max(d2, 1e-99)              */
        movapd  %xmm8, %xmm10            /* d1                          */
        divsd   %xmm9, %xmm10            /* xmm10 = b                   */

        /* z = d1 / (gamma[i] * p[i])                                  */
        movapd  %xmm2, %xmm9             /* p[i]                        */
        mulsd   %xmm7, %xmm9             /* p[i]*gamma[i]               */
        divsd   %xmm9, %xmm8             /* xmm8 = z                    */

        /* a = max(0, min(1, (0.85 - b)/0.10))                         */
        movsd   .Lc85(%rip), %xmm9
        subsd   %xmm10, %xmm9            /* 0.85 - b                    */
        divsd   .Lc10(%rip), %xmm9       /* / 0.10                      */
        maxsd   %xmm13, %xmm9            /* max(0, .)                   */
        minsd   %xmm12, %xmm9            /* min(1, .)   -> a            */

        /* g = min(1, (0.75 - z)/0.50)   ( = * 2.0, exactly )          */
        movsd   .Lc75(%rip), %xmm10
        subsd   %xmm8, %xmm10            /* 0.75 - z                    */
        mulsd   .Lc2(%rip), %xmm10       /* * 2.0                       */
        minsd   %xmm12, %xmm10           /* min(1, .)   -> g            */

        /* f = max(a, g)                                               */
        maxsd   %xmm9, %xmm10            /* xmm10 = f                   */

        /* cond = (u[i+1] < u[i]) ;  result = cond ? f : 1.0           */
        movapd  %xmm6, %xmm9             /* u[i+1]                      */
        cmpltsd %xmm5, %xmm9             /* mask = u[i+1] < u[i]        */
        andpd   %xmm9, %xmm10            /* f & mask                    */
        andnpd  %xmm12, %xmm9            /* ~mask & 1.0                 */
        orpd    %xmm9, %xmm10            /* blend                       */

        /* flat[i] = min(1, f)                                          */
        minsd   %xmm12, %xmm10
        movsd   %xmm10, (%rdx)
        addq    $8, %rdx

        /* roll the pressure window and fetch the next cell            */
        movapd  %xmm1, %xmm0             /* p[i-1] -> p[i-2]            */
        movapd  %xmm2, %xmm1
        movapd  %xmm3, %xmm2
        movapd  %xmm4, %xmm3
        addq    $56, %r8                 /* next cell                   */
        movsd   224(%r8), %xmm4          /* p[i+2] of the new cell      */
        movsd    88(%r8), %xmm5          /* u[i]                        */
        movsd   144(%r8), %xmm6          /* u[i+1]                      */
        movsd   104(%r8), %xmm7          /* gamma[i]                    */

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
.Lc2:   .double 2.0

        .section .note.GNU-stack,"",@progbits
