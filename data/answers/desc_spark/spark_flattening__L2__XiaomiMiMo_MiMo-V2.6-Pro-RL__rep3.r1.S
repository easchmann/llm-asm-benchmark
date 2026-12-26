/*
 * void spark_flattening(long n, const double *q, double *flat);
 *
 * q   : primitive state of the n+6 cells numbered -3 .. n+2, 7 doubles per cell:
 *         [0] density, [1] x-velocity, [2] y-velocity, [3] z-velocity,
 *         [4] pressure, [5] gamma, [6] internal energy per unit volume
 *       value v of cell i  ->  q[7*(i+3) + v]
 * flat: output, flat[i] belongs to cell i (0 <= i < n)
 *
 * For j = i-1, i, i+1:
 *   Dp_j = |p_{j+1} - p_{j-1}|
 *   b_j  = Dp_j / max(eta, |p_{j+2} - p_{j-2}|),   eta = 1e-99
 *   Z_j  = Dp_j / (gamma_j * p_j)
 *   a_j  = max(0, min(1, (0.85 - b_j) / (0.85 - 0.75)))
 *   c_j  = min(1, (0.75 - Z_j) / (0.75 - 0.25))
 *   f_j  = max(a_j, c_j)   if u_{j+1} < u_{j-1}      (STRICT <)
 *        = 1               otherwise
 *   flat_i = min(f_{i-1}, f_i, f_{i+1})
 *
 * Register map:
 *   %rdi = n, %rsi = q, %rdx = flat, %rcx = remaining count, %r8 = &p_j
 *   %r8 = q + 56*(j+3) + 32, hence
 *     p_{j-2} -112   p_{j-1} -56   p_j 0   p_{j+1} +56   p_{j+2} +112
 *     gamma_j +8     u_{j+1} +32   u_{j-1} -80
 *   xmm4  = 0.0        xmm8 = 1.0
 *   xmm9  = 0.85       xmm10 = 0.75      xmm11 = 1e-99
 *   xmm12 = 0x7FFFFFFFFFFFFFFF (|.| mask)
 *   xmm13 = 0.85 - 0.75 as a double (0x3FB9999999999998)
 *   xmm14 = f_{j-1}, xmm15 = f_j   (sliding window)
 *   xmm0..xmm3, xmm5..xmm7 are scratch inside COMPUTE_F.
 *
 * GNU as, AT&T syntax, x86-64 System V.
 */

        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function

        /* ------------------------------------------------------------
         * COMPUTE_F : f_j for the cell whose pressure is at (%r8)
         * Result in %xmm3.  Destroys xmm0..xmm3, xmm5..xmm7.
         * xmm4, xmm8..xmm15 are preserved.  No branches, no calls.
         * ---------------------------------------------------------- */
        .macro  COMPUTE_F
        /* Delta p_j = |p_{j+1} - p_{j-1}| */
        movsd   56(%r8), %xmm0
        subsd   -56(%r8), %xmm0
        andpd   %xmm12, %xmm0

        /* denom = max(eta, |p_{j+2} - p_{j-2}|) */
        movsd   112(%r8), %xmm1
        subsd   -112(%r8), %xmm1
        andpd   %xmm12, %xmm1
        maxsd   %xmm11, %xmm1

        /* b_j */
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2

        /* a_j = max(0, min(1, (0.85 - b_j)/(0.85 - 0.75))) */
        movsd   %xmm9, %xmm3
        subsd   %xmm2, %xmm3
        divsd   %xmm13, %xmm3
        minsd   %xmm8, %xmm3
        maxsd   %xmm4, %xmm3

        /* Z_j = Delta p_j / (gamma_j * p_j) */
        movsd   8(%r8), %xmm5
        mulsd   0(%r8), %xmm5
        movsd   %xmm0, %xmm6
        divsd   %xmm5, %xmm6

        /* c_j = min(1, (0.75 - Z_j)/(0.75 - 0.25))  =  (0.75-Z_j)/0.5 */
        movsd   %xmm10, %xmm7
        subsd   %xmm6, %xmm7
        divsd   .Lc_half(%rip), %xmm7
        minsd   %xmm8, %xmm7

        /* max(a_j, c_j) */
        maxsd   %xmm7, %xmm3

        /* select f_j : 1  unless  u_{j+1} < u_{j-1}  (strict!) */
        movsd   32(%r8), %xmm7            /* u_{j+1}                */
        cmpsd   $1, -80(%r8), %xmm7       /* mask = (u_{j+1} < u_{j-1}) */
        andpd   %xmm7, %xmm3              /* t   if mask else 0     */
        andnpd  %xmm8, %xmm7              /* 1.0 if !mask else 0    */
        orpd    %xmm7, %xmm3              /* f_j                    */
        .endm

spark_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        testq   %rdi, %rdi
        jle     .Lret

        movsd   .Lc_one(%rip), %xmm8
        movsd   .Lc_085(%rip), %xmm9
        movsd   .Lc_075(%rip), %xmm10
        movsd   .Lc_eta(%rip), %xmm11
        movsd   .Lc_denA(%rip), %xmm13
        pxor    %xmm4, %xmm4
        pcmpeqd %xmm12, %xmm12
        psrlq   $1, %xmm12                /* 0x7FFFFFFFFFFFFFFF */

        movq    %rdi, %rcx                /* loop count = n */

        /* f_{-1} : j = -1  ->  &p_{-1} = q + 144 */
        leaq    144(%rsi), %r8
        COMPUTE_F
        movapd  %xmm3, %xmm14             /* xmm14 = f_{-1} */

        addq    $56, %r8                  /* j = 0 */
        COMPUTE_F
        movapd  %xmm3, %xmm15             /* xmm15 = f_0 */

        addq    $56, %r8                  /* j = 1 */
        testq   %rcx, %rcx
        jle     .Lret

        .p2align 4
.Lloop:                                  /* j = 1 .. n */
        COMPUTE_F                        /* f_j in xmm3             */
        movapd  %xmm14, %xmm5
        minsd   %xmm15, %xmm5            /* min(f_{i-1}, f_i)       */
        minsd   %xmm3,  %xmm5            /* min(...., f_{i+1})      */
        movsd   %xmm5, (%rdx)            /* flat[i], i = j-1        */
        addq    $8, %rdx
        movapd  %xmm15, %xmm14           /* slide window            */
        movapd  %xmm3,  %xmm15
        addq    $56, %r8                 /* next cell               */
        decq    %rcx
        jnz     .Lloop

.Lret:
        ret

        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .p2align 3
.Lc_one:  .quad 0x3FF0000000000000        /* 1.0                        */
.Lc_085:  .quad 0x3FEB333333333333        /* 0.85 (nearest double)      */
.Lc_075:  .quad 0x3FE8000000000000        /* 0.75                       */
.Lc_half: .quad 0x3FE0000000000000        /* 0.5 = 0.75 - 0.25          */
.Lc_eta:  .double 1e-99                   /* eta                        */
.Lc_denA: .quad 0x3FB9999999999998        /* 0.85 - 0.75 (double result)*/
