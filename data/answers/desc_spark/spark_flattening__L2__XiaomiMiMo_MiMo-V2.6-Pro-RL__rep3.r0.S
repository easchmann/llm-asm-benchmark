/*
 * void spark_flattening(long n, const double *q, double *flat);
 *
 * q : state of cells -3..n+2, 7 doubles per cell:
 *     [0] density, [1] vx, [2] vy, [3] vz, [4] pressure, [5] gamma, [6] energy
 *     value v of cell i  ->  q[7*(i+3)+v]
 * flat : n output values, flat[i] = flattening coefficient of cell i
 *
 * For j = i-1, i, i+1:
 *   Dp_j = |p_{j+1} - p_{j-1}|
 *   b_j  = Dp_j / max(1e-99, |p_{j+2} - p_{j-2}|)
 *   Z_j  = Dp_j / (gamma_j * p_j)
 *   a_j  = max(0, min(1, (0.85 - b_j) / (0.85 - 0.75)))
 *   f_j  = max(a_j, min(1, (0.75 - Z_j) / (0.75 - 0.25)))  if u_{j+1} < u_{j-1}
 *        = 1                                               otherwise
 *   flat_i = min(f_{i-1}, f_i, f_{i+1})
 *
 * Register map used inside the loop (p_j addressed through %r8):
 *   %r8  = &p_j = q + 56*(j+3) + 32
 *     p_{j-2}, p_{j-1}, p_j, p_{j+1}, p_{j+2} : -112, -56, 0, +56, +112
 *     gamma_j : +8 ; u_{j+1} : +32 ; u_{j-1} : -80
 *   xmm9  = 0.85, xmm10 = 0.75, xmm11 = 1e-99, xmm8 = 1.0, xmm4 = 0.0
 *   xmm13 = 0.85 - 0.75 (rounded to double), xmm12 = |.| mask
 *   xmm14 = f_{j-2}, xmm15 = f_{j-1}, computed f_j lands in xmm3
 *
 * GNU as, AT&T syntax, x86-64 System V.
 */

        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function

        /* ------------------------------------------------------------
         * MACRO: computes f_j for the cell whose pressure is at (%r8)
         * result in %xmm3 ; destroys xmm0..xmm7, keeps xmm4 (zero),
         * xmm8..xmm15 constants / window.  No branches, no calls.
         * ---------------------------------------------------------- */
        .macro  COMPUTE_F
        movsd   56(%r8), %xmm0        /* p_{j+1}                    */
        subsd   -56(%r8), %xmm0       /* p_{j+1} - p_{j-1}          */
        andpd   %xmm12, %xmm0         /* Delta p_j                  */

        movsd   112(%r8), %xmm1       /* p_{j+2}                    */
        subsd   -112(%r8), %xmm1      /* p_{j+2} - p_{j-2}          */
        andpd   %xmm12, %xmm1         /* |p_{j+2} - p_{j-2}|        */
        maxsd   %xmm11, %xmm1         /* max(eta, |...|)            */

        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2          /* b_j                        */

        movsd   %xmm9, %xmm3          /* 0.85                       */
        subsd   %xmm2, %xmm3          /* 0.85 - b_j                 */
        divsd   %xmm13, %xmm3         /* / (0.85 - 0.75)            */
        minsd   %xmm8, %xmm3          /* min(1, ...)                */
        maxsd   %xmm4, %xmm3          /* a_j = max(0, min(1, ...))   */

        movsd   8(%r8), %xmm5         /* gamma_j                    */
        mulsd   0(%r8), %xmm5         /* gamma_j * p_j              */
        movsd   %xmm0, %xmm6          /* Delta p_j                  */
        divsd   %xmm5, %xmm6          /* Z_j                        */

        movsd   %xmm10, %xmm7         /* 0.75                       */
        subsd   %xmm6, %xmm7          /* 0.75 - Z_j                 */
        addsd   %xmm7, %xmm7          /* / (0.75 - 0.25)  (exact)    */
        minsd   %xmm8, %xmm7          /* min(1, ...)                */

        maxsd   %xmm7, %xmm3          /* max(a_j, min(1, ...))       */

        movsd   32(%r8), %xmm7        /* u_{j+1}                    */
        cmpsd   $2, -80(%r8), %xmm7   /* mask = (u_{j+1} < u_{j-1})  */
        andpd   %xmm7, %xmm3          /* t  if mask else 0          */
        andnpd  %xmm8, %xmm7          /* 1  if !mask else 0         */
        orpd    %xmm7, %xmm3          /* f_j                        */
        .endm

spark_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        movsd   .Lc_one(%rip), %xmm8
        movsd   .Lc_085(%rip), %xmm9
        movsd   .Lc_075(%rip), %xmm10
        movsd   .Lc_eta(%rip), %xmm11
        movsd   .Lc_denA(%rip), %xmm13
        pxor    %xmm4, %xmm4
        pcmpeqd %xmm12, %xmm12
        psllq   $1, %xmm12            /* sign-bit clear mask        */

        movq    %rdi, %rcx            /* loop counter = n           */

        /* f_{-1} : j = -1  ->  &p_{-1} = q + 144 */
        leaq    144(%rsi), %r8
        COMPUTE_F
        movapd  %xmm3, %xmm14         /* xmm14 = f_{-1}             */

        addq    $56, %r8              /* j = 0 : &p_0 = q + 200     */
        COMPUTE_F
        movapd  %xmm3, %xmm15         /* xmm15 = f_0                */

        addq    $56, %r8              /* j = 1 : &p_1 = q + 256     */
        testq   %rcx, %rcx
        jle     .Ldone

        .p2align 4
.Lloop:                              /* j = 1 .. n                  */
        COMPUTE_F                     /* f_j in xmm3                */
        movapd  %xmm14, %xmm5
        minsd   %xmm15, %xmm5         /* min(f_{i-1}, f_i)          */
        minsd   %xmm3,  %xmm5         /* min(..., f_{i+1})          */
        movsd   %xmm5, (%rdx)         /* flat[i] , i = j-1          */
        addq    $8, %rdx
        movapd  %xmm15, %xmm14        /* shift window               */
        movapd  %xmm3,  %xmm15
        addq    $56, %r8              /* next cell                  */
        decq    %rcx
        jnz     .Lloop

.Ldone:
        ret

        .section .rodata
        .p2align 3
.Lc_one:  .quad 0x3FF0000000000000   /* 1.0                         */
.Lc_085:  .quad 0x3FEB333333333333   /* 0.85 (nearest double)      */
.Lc_075:  .quad 0x3FE8000000000000   /* 0.75                        */
.Lc_eta:  .double 1e-99              /* eta                         */
.Lc_denA: .quad 0x3FB9999999999998   /* 0.85 - 0.75 (nearest double) */
