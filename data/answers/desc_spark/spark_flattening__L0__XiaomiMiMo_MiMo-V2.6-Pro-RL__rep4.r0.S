/*
 * spark_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n      rsi = q      rdx = flat
 *
 * Cell layout (G = 3):  Q(i,v) = q[7*(i+3)+v],  v = 0..6 =
 *   DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE.
 *
 * Byte offset of cell c's DENS from q is   56*c + 168.
 *
 * For every output i we need f(i-1), f(i), f(i+1), where f(c) is the
 * per-cell factor of the reference C code.  Hence flat[i] is a
 * radius-1 min-filter over f.  We therefore stream f(c) for
 * c = -1,0,1,...,n with a sliding window of three values, i.e. each
 * f is evaluated exactly once (n+2 evaluations for n outputs).
 *
 * f(c) uses:  P(c-2), P(c-1), P(c), P(c+1), P(c+2), G(c),
 *             VELX(c-1), VELX(c+1).
 */

        .text

        /*-----------------------------------------------------------------
         * COMPUTE_F
         *   in : %rax = address of cell c's DENS field
         *                 (= q + 56*c + 168)
         *   out: %xmm0 = f(c)
         *   clobbers xmm0..xmm11
         *   %xmm12 must hold  fl(fl(0.85) - fl(0.75)),  computed once by
         *   the caller exactly like the C expression "0.85 - 0.75".
         *   Uses only the numeric labels 7, 8 and 9.
         *-----------------------------------------------------------------*/
        .macro COMPUTE_F
        /* load the stencil (offsets relative to %rax) */
        movsd   -80(%rax), %xmm1        /* P(c-2)   */
        movsd   -24(%rax), %xmm2        /* P(c-1)   */
        movsd    32(%rax), %xmm3        /* P(c)     */
        movsd    88(%rax), %xmm4        /* P(c+1)   */
        movsd   144(%rax), %xmm5        /* P(c+2)   */
        movsd    40(%rax), %xmm6        /* G(c)     */
        movsd   -48(%rax), %xmm7        /* VELX(c-1)*/
        movsd    64(%rax), %xmm8        /* VELX(c+1)*/

        /* dp = P(c+1)-P(c-1) ,  dp2 = P(c+2)-P(c-2) */
        movapd  %xmm4, %xmm9
        subsd   %xmm2, %xmm9            /* dp                       */
        subsd   %xmm1, %xmm5            /* dp2                      */

        /* ad = |dp| , ad2 = |dp2| */
        andpd   .LC_absmask(%rip), %xmm9
        andpd   .LC_absmask(%rip), %xmm5

        /* beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99) */
        maxsd   .LC_tiny(%rip), %xmm5   /* max(ad2, 1e-99)          */
        movapd  %xmm9, %xmm10
        divsd   %xmm5, %xmm10           /* beta                     */

        /* z = ad / (G(c) * P(c)) */
        mulsd   %xmm3, %xmm6            /* g*p                      */
        divsd   %xmm6, %xmm9            /* z                        */

        /* f = (0.85 - beta)/(0.85-0.75), clamped to [0,1] */
        movsd   .LC_085(%rip), %xmm0
        subsd   %xmm10, %xmm0
        divsd   %xmm12, %xmm0           /* xmm12 = fl(0.85)-fl(0.75)*/
        minsd   .LC_one(%rip), %xmm0    /* = f < 1.0 ? f : 1.0      */
        maxsd   .LC_zero(%rip), %xmm0   /* = f > 0.0 ? f : 0.0      */

        /* if (VELX(c+1) < VELX(c-1)) { ... }  else { f = 1.0; } */
        ucomisd %xmm7, %xmm8            /* compare VELX(c+1) ? VELX(c-1) */
        jp      9f                      /* NaN  ->  not less-than   */
        jb      8f                      /* VELX(c+1) < VELX(c-1)    */
9:      movsd   .LC_one(%rip), %xmm0    /* f = 1.0                  */
        jmp     7f
8:      movsd   .LC_075(%rip), %xmm11
        subsd   %xmm9, %xmm11           /* 0.75 - z                 */
        addsd   %xmm11, %xmm11          /* /(0.75-0.25) == *2       */
        minsd   .LC_one(%rip), %xmm11   /* fz < 1 ? fz : 1          */
        maxsd   .LC_zero(%rip), %xmm11  /* fz > 0 ? fz : 0          */
        maxsd   %xmm11, %xmm0           /* f = f > fz ? f : fz      */
7:
        .endm

        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening,@function
spark_flattening:
        movq    %rdi, %r8               /* loop counter = n         */
        testq   %r8, %r8
        jle     .Ldone

        /* f_prev = f(-1) , f_cur = f(0) */
        movsd   .LC_085(%rip), %xmm12
        subsd   .LC_075(%rip), %xmm12    /* xmm12 = fl(0.85)-fl(0.75) */

        leaq    112(%rsi), %rax         /* cell -1 : q + 56*(-1)+168 */
        COMPUTE_F                       /* f(-1)                     */
        movapd  %xmm0, %xmm13           /* f_prev                    */
        addq    $56, %rax               /* cell  0                   */
        COMPUTE_F                       /* f(0)                      */
        movapd  %xmm0, %xmm14           /* f_cur                     */

        .p2align 4
.Lloop:
        addq    $56, %rax               /* cell i+1                  */
        COMPUTE_F                       /* f(i+1) in %xmm0           */

        movapd  %xmm13, %xmm1
        minsd   %xmm14, %xmm1
        minsd   %xmm0,  %xmm1           /* min of the three f's      */
        movsd   %xmm1, (%rdx)           /* flat[i] = m               */
        addq    $8, %rdx

        movapd  %xmm14, %xmm13          /* f_prev = f_cur            */
        movapd  %xmm0,  %xmm14          /* f_cur   = f(i+1)          */

        decq    %r8
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align 16
.LC_absmask:                            /* |x| mask for 2 doubles   */
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LC_one:
        .double 1.0
.LC_zero:
        .double 0.0
.LC_tiny:
        .double 1e-99
.LC_085:
        .double 0.85
.LC_075:
        .double 0.75

        .section .note.GNU-stack,"",@progbits
