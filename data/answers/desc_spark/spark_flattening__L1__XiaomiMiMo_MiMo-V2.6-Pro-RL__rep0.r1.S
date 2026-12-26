/*
 *  spark_flattening(long n, const double *q, double *flat)
 *
 *  x86-64 System V AMD64:  %rdi = n, %rsi = q, %rdx = flat
 *  GNU assembler, AT&T syntax.  SSE2 only (AVX/AVX2 legal, AVX-512 not used).
 *
 *  q[] holds the n+6 cells numbered -3 .. n+2, 7 doubles per cell:
 *      +0 density, +8 x-velocity, +16 y-velocity, +24 z-velocity,
 *      +32 pressure, +40 gamma, +48 internal energy.
 *
 *  With cell j at byte offset 56*(j+3) from q:
 *      p[j]     = q + 56*j + 200
 *      u[j]     = q + 56*j + 176   (= p[j] - 24)
 *      gamma[j] = q + 56*j + 208   (= p[j] + 8)
 *
 *  Per cell j we compute
 *
 *      d1    = |p[j+1] - p[j-1]| ,   d2 = |p[j+2] - p[j-2]|
 *      beta  = d1 / max(d2, 1e-99)
 *      z     = d1 / (gamma[j] * p[j])
 *      fbase = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
 *      fcond = max(0, min(1, (0.75 - z)   / (0.75 - 0.25)))
 *      f[j]  = (u[j+1] < u[j-1]) ? max(fbase, fcond) : 1.0
 *
 *  and  flat[i] = min( f[i-1], f[i], f[i+1] ).
 *
 *  Needed j values: j = -1, 0, 1, ..., n.  A pointer (in %rax) to p[j] is
 *  walked in steps of 56 bytes; f[-1] and f[0] are precomputed, then the loop
 *  j = 1..n stores min(f[j-2], f[j-1], f[j]) to flat[j-1] = flat[i], i = j-1.
 *  All reads of one step lie in [p[j]-112, p[j]+112], i.e. in cells -3..n+2.
 */

        .text

/*
 *  CALC_F:  f[j] for the cell whose pressure address is %rax.
 *           Result in %xmm15.  Clobbers %xmm0 - %xmm7 only.
 */
        .macro  CALC_F
        movsd   -112(%rax), %xmm0       /* p[j-2] */
        movsd    -56(%rax), %xmm1       /* p[j-1] */
        movsd      0(%rax), %xmm2       /* p[j]   */
        movsd     56(%rax), %xmm3       /* p[j+1] */
        movsd    112(%rax), %xmm4       /* p[j+2] */

        /* d1 = |p[j+1] - p[j-1]| */
        movsd   %xmm3, %xmm5
        subsd   %xmm1, %xmm5
        andpd   .Labs(%rip), %xmm5              /* d1 */

        /* d2 = |p[j+2] - p[j-2]| */
        movsd   %xmm4, %xmm6
        subsd   %xmm0, %xmm6
        andpd   .Labs(%rip), %xmm6              /* d2 */

        /* beta = d1 / max(d2, 1e-99) */
        maxsd   .L1e99(%rip), %xmm6             /* max(d2, 1e-99) */
        movsd   %xmm5, %xmm7                    /* keep d1 for z   */
        divsd   %xmm6, %xmm5                    /* beta            */

        /* z = d1 / (gamma[j] * p[j]) */
        movsd   8(%rax), %xmm1                  /* gamma[j]        */
        mulsd   %xmm2, %xmm1                    /* gamma[j]*p[j]   */
        divsd   %xmm1, %xmm7                    /* z               */

        /* fbase = max(0, min(1, (0.85 - beta) / (0.85 - 0.75))) */
        movsd   .L085(%rip), %xmm2
        subsd   %xmm5, %xmm2                    /* 0.85 - beta     */
        divsd   .L085m075(%rip), %xmm2          /* /(0.85-0.75)    */
        minsd   .Lone(%rip), %xmm2
        maxsd   .Lzero(%rip), %xmm2             /* fbase in [0,1]  */

        /* fcond = max(0, min(1, (0.75 - z) / (0.75 - 0.25))) */
        movsd   .L075(%rip), %xmm3
        subsd   %xmm7, %xmm3                    /* 0.75 - z        */
        divsd   .L075m025(%rip), %xmm3          /* /(0.75-0.25)    */
        minsd   .Lone(%rip), %xmm3
        maxsd   .Lzero(%rip), %xmm3             /* fcond in [0,1]  */

        maxsd   %xmm3, %xmm2                    /* max(fbase,fcond)*/

        /* f = (u[j+1] < u[j-1]) ? max(...) : 1.0   (branch free) */
        movsd   -80(%rax), %xmm0                /* u[j-1]          */
        movsd    32(%rax), %xmm1                /* u[j+1]          */
        cmpltsd %xmm0, %xmm1                    /* mask = u1<u_1   */
        andpd   %xmm1, %xmm2                    /* max() where mask*/
        movsd   .Lone(%rip), %xmm4              /* 1.0 (hi bits 0) */
        andnpd  %xmm4, %xmm1                    /* 1.0 where !mask */
        orpd    %xmm1, %xmm2                    /* f               */
        movsd   %xmm2, %xmm15
        .endm


        .globl  spark_flattening
        .type   spark_flattening, @function

spark_flattening:
        movq    %rdi, %rcx              /* loop count = n               */

        /* f[-1] : %rax = &p[-1] = q + 56*(-1) + 200 = q + 144 */
        leaq    144(%rsi), %rax
        CALC_F                          /* -> %xmm15                    */
        movsd   %xmm15, %xmm13          /* f[j-2] = f[-1]               */

        /* f[0] */
        addq    $56, %rax               /* q + 200 = &p[0]              */
        CALC_F
        movsd   %xmm15, %xmm14          /* f[j-1] = f[0]                */

        /* main loop: j = 1 .. n */
        addq    $56, %rax               /* q + 256 = &p[1]              */
.Lloop:
        CALC_F                          /* f[j] -> %xmm15               */

        movsd   %xmm13, %xmm0
        minsd   %xmm14, %xmm0
        minsd   %xmm15, %xmm0           /* min(f[j-2], f[j-1], f[j])    */
        movsd   %xmm0, (%rdx)           /* flat[j-1]                    */

        addq    $8, %rdx                /* next flat element            */
        addq    $56, %rax               /* next cell                    */
        movsd   %xmm14, %xmm13
        movsd   %xmm15, %xmm14
        decq    %rcx
        jnz     .Lloop

        ret
        .size   spark_flattening, .-spark_flattening


        .section        .rodata
        .align  16
.Labs:                                  /* |x| mask (m128, 16-aligned)   */
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.Lzero:
        .double 0.0
.Lone:
        .double 1.0
.L1e99:
        .double 1e-99
.L085:
        .double 0.85
.L075:
        .double 0.75
.L085m075:                              /* fl(fl(0.85) - fl(0.75))       */
        .quad   0x3fb9999999999998
.L075m025:                              /* fl(fl(0.75) - fl(0.25)) = 0.5 */
        .double 0.5

        .section        .note.GNU-stack,"",@progbits
