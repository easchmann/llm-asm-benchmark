/*
 *  spark_flattening(long n, const double *q, double *flat)
 *
 *  x86-64 System V AMD64:  %rdi = n, %rsi = q, %rdx = flat
 *  GNU assembler, AT&T syntax.
 *
 *  q[] holds the n+6 cells -3 .. n+2, 7 doubles each:
 *      +0  density, +8 x-velocity, +16 y-velocity, +24 z-velocity,
 *      +32 pressure, +40 gamma, +48 internal energy.
 *  With cell i at byte 56*(i+3) from q, the fields used here are
 *      p[j]     at  q + 56*j + 200        (+32 in the cell)
 *      u[j]     at  q + 56*j + 176        (+8  in the cell)
 *      gamma[j] at  q + 56*j + 208        (+40 in the cell)
 *
 *  For every j the code builds
 *
 *      d1    = |p[j+1] - p[j-1]| ,  d2 = |p[j+2] - p[j-2]|
 *      beta  = d1 / max(d2, 1e-99)
 *      z     = d1 / (gamma[j] * p[j])
 *      fbase = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
 *      fcond = max(0, min(1, (0.75 - z)   / (0.75 - 0.25)))
 *      f[j]  = (u[j+1] < u[j-1]) ? max(fbase, fcond) : 1.0
 *
 *  and finally
 *
 *      flat[i] = min( f[i-1], f[i], f[i+1] ).
 *
 *  So the whole run needs f[j] for j = -1, 0, 1, ..., n.  The function
 *  walks a pointer to p[j] through those j (in steps of 56 bytes), keeps
 *  the two preceding f values in registers and stores
 *  min(f[j-2], f[j-1], f[j]) into flat[j-1], which is exactly flat[i] with
 *  i = j-1 for j = 1..n.  All 8 memory accesses of one step fit in
 *  [p[j]-112, p[j]+112], i.e. inside cells -3 .. n+2.
 */

        .text

/*
 *  CALC_F: compute f[j] of the cell whose pressure address is in %rax
 *          (= q + 56*j + 200).  Result in %xmm15.  Clobbers xmm0 - xmm7.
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
        andpd   .Labs(%rip), %xmm5              /* xmm5 = d1 */

        /* d2 = |p[j+2] - p[j-2]| */
        movsd   %xmm4, %xmm6
        subsd   %xmm0, %xmm6
        andpd   .Labs(%rip), %xmm6              /* xmm6 = d2 */

        /* beta = d1 / max(d2, 1e-99) */
        maxsd   .L1e99(%rip), %xmm6             /* max(d2, 1e-99) */
        movsd   %xmm5, %xmm7                    /* keep d1 for z   */
        divsd   %xmm6, %xmm5                    /* xmm5 = beta     */

        /* z = d1 / (gamma[j] * p[j]) */
        movsd   8(%rax), %xmm1                  /* gamma[j]        */
        mulsd   %xmm2, %xmm1                    /* gamma[j]*p[j]   */
        divsd   %xmm1, %xmm7                    /* xmm7 = z        */

        /* fbase = max(0, min(1, (0.85 - beta) / (0.85 - 0.75))) */
        movsd   .L085(%rip), %xmm2
        subsd   %xmm5, %xmm2                    /* 0.85 - beta     */
        divsd   .L085m075(%rip), %xmm2
        minsd   .Lone(%rip), %xmm2
        maxsd   .Lzero(%rip), %xmm2             /* fbase           */

        /* fcond = max(0, min(1, (0.75 - z) / (0.75 - 0.25))) */
        movsd   .L075(%rip), %xmm3
        subsd   %xmm7, %xmm3                    /* 0.75 - z        */
        divsd   .L075m025(%rip), %xmm3
        minsd   .Lone(%rip), %xmm3
        maxsd   .Lzero(%rip), %xmm3             /* fcond           */

        maxsd   %xmm3, %xmm2                    /* max             */

        /* f = (u[j+1] < u[j-1]) ? max(...) : 1.0   (branch free) */
        movsd   -80(%rax), %xmm0                /* u[j-1]          */
        movsd    32(%rax), %xmm1                /* u[j+1]          */
        cmpltsd %xmm0, %xmm1                    /* mask            */
        andpd   %xmm1, %xmm2                    /* fmax where mask */
        movsd   .Lone(%rip), %xmm4              /* 1.0 (high = 0)  */
        andnpd  %xmm4, %xmm1                    /* 1.0 where !mask */
        orpd    %xmm1, %xmm2                    /* f               */
        movsd   %xmm2, %xmm15
        .endm


        .globl  spark_flattening
        .type   spark_flattening, @function

spark_flattening:
        /* f[-1] */
        leaq    144(%rsi), %rax                 /* q + 56*(-1) + 200 */
        CALC_F
        movsd   %xmm15, %xmm13                  /* f[j-2] = f[-1]    */

        /* f[0]  */
        addq    $56, %rax                       /* q + 56*0 + 200    */
        CALC_F
        movsd   %xmm15, %xmm14                  /* f[j-1] = f[0]     */

        /* main loop: j = 1 .. n   (%rcx = n, %rdx = running flat ptr) */
        leaq    256(%rsi), %rax                 /* q + 56*1 + 200    */
.Lloop:
        CALC_F                                  /* f[j] -> xmm15     */

        movsd   %xmm13, %xmm0
        minsd   %xmm14, %xmm0
        minsd   %xmm15, %xmm0                   /* min(f[j-2..j])    */
        movsd   %xmm0, (%rdx)                   /* flat[j-1]         */

        addq    $8, %rdx
        addq    $56, %rax
        movsd   %xmm14, %xmm13
        movsd   %xmm15, %xmm14
        decq    %rcx
        jnz     .Lloop

        ret
        .size   spark_flattening, .-spark_flattening


        .section        .rodata
        .align  16
.Labs:                                          /* |x| mask (128 bit) */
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
.L085m075:                                      /* exact 0.85 - 0.75 */
        .quad   0x3fb9999999999998
.L075m025:                                      /* exact 0.75 - 0.25 */
        .double 0.5
