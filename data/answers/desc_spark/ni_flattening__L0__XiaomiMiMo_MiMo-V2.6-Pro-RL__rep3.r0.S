/*
 * ni_flattening — x86-64, System V AMD64 ABI, GNU assembler (AT&T), SSE2-based.
 *
 *   void ni_flattening(long n, const double *q, double *flat);
 *
 *   rdi = n        (runtime value, >= 1)
 *   rsi = q        (n+4 cells, indices -2 .. n+1, 7 doubles per cell)
 *   rdx = flat     (n output doubles, flat[i] for cell i)
 *
 * Cell layout:  Q(i, v) = q[7*(i+2) + v]
 *               v = DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE   (0..6)
 *
 * With  p = q + 112  ==  &Q(0,0)   (byte 112 = 7*2 doubles),
 * the per-iteration pointer p advances by 56 bytes (one cell) and the
 * needed quantities sit at fixed displacements:
 *
 *      Q(i+1, PRES) :  88        Q(i-1, PRES) : -24
 *      Q(i+2, PRES) : 144        Q(i-2, PRES) : -80
 *      Q(i,   GAMC) :  40        Q(i,   PRES) :  32
 *      Q(i+1, VELX) :  64        Q(i,   VELX) :   8
 *
 * All scalar SSE2 loads/stores (no alignment requirement), op order matches
 * the reference C exactly (including the two divisions by 0.10 and 0.50), so
 * results are bit-identical to the C version (absent impossible NaN
 * corner cases).  Comparison semantics are used for the velocity test so
 * that a NaN velocity makes the branch be taken the same way as in C.
 * Registers xmm0..xmm5 are scratch; xmm8..xmm15 hold constants.
 */

        .text
        .p2align 4,,15
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi
        jle     .Lret                       /* n <= 0: nothing to do      */

        leaq    112(%rsi), %rax             /* rax = &Q(0,0)             */

        movsd   .Lc_abs(%rip), %xmm8        /* 0x7fffffffffffffff        */
        movsd   .Lc_eps(%rip), %xmm9        /* 1e-99                     */
        movsd   .Lc_085(%rip), %xmm10       /* 0.85                      */
        movsd   .Lc_010(%rip), %xmm11       /* 0.10                      */
        movsd   .Lc_1  (%rip), %xmm12       /* 1.0                       */
        movsd   .Lc_075(%rip), %xmm13       /* 0.75                      */
        movsd   .Lc_050(%rip), %xmm14       /* 0.50                      */
        movsd   .Lc_0  (%rip), %xmm15       /* 0.0                       */

        .p2align 4
.Lloop:
        /* dp  = |Q(i+1,PRES) - Q(i-1,PRES)|
           dp2 = |Q(i+2,PRES) - Q(i-2,PRES)|                        */
        movsd    88(%rax), %xmm0            /* Q(i+1, PRES)          */
        subsd   -24(%rax), %xmm0            /* dp  (signed)          */
        movsd   144(%rax), %xmm1            /* Q(i+2, PRES)          */
        subsd   -80(%rax), %xmm1            /* dp2 (signed)          */
        andpd   %xmm8, %xmm0                /* |dp|                  */
        andpd   %xmm8, %xmm1                /* |dp2|                 */

        /* b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)                     */
        movsd   %xmm1, %xmm2
        maxsd   %xmm9, %xmm2                /* max(dp2, 1e-99)       */
        movsd   %xmm0, %xmm3
        divsd   %xmm2, %xmm3                /* b                     */

        /* z = dp / (Q(i,GAMC) * Q(i,PRES))                         */
        movsd    40(%rax), %xmm2            /* Q(i, GAMC)            */
        mulsd    32(%rax), %xmm2            /* gamma * pressure      */
        movsd   %xmm0, %xmm4
        divsd   %xmm2, %xmm4                /* z                     */

        /* a = clamp01((0.85 - b) / 0.10)                           */
        movsd   %xmm10, %xmm2               /* 0.85                  */
        subsd   %xmm3, %xmm2                /* 0.85 - b              */
        divsd   %xmm11, %xmm2               /* / 0.10                */
        minsd   %xmm12, %xmm2               /* <= 1.0                */
        maxsd   %xmm15, %xmm2               /* >= 0.0   -> a         */

        /* if (Q(i+1,VELX) < Q(i,VELX)) ...                         */
        movsd    64(%rax), %xmm5            /* Q(i+1, VELX)          */
        comisd   8(%rax), %xmm5             /* compare with Q(i,VELX)*/
        jae     .Lf1                        /* not less  -> f = 1.0  */
        jp      .Lf1                        /* unordered -> f = 1.0  */

        /* fz = clamp01((0.75 - z) / 0.50);  f = max(a, fz)         */
        movsd   %xmm13, %xmm5               /* 0.75                  */
        subsd   %xmm4, %xmm5                /* 0.75 - z              */
        divsd   %xmm14, %xmm5               /* / 0.50                */
        minsd   %xmm12, %xmm5               /* <= 1.0                */
        maxsd   %xmm15, %xmm5               /* >= 0.0   -> fz        */
        maxsd   %xmm5, %xmm2                /* f = max(a, fz)        */
.Lf1:
        minsd   %xmm12, %xmm2               /* flat[i] = min(f,1.0)  */
        movsd   %xmm2, (%rdx)

        addq    $56, %rax                   /* next cell             */
        addq    $8, %rdx                    /* next output           */
        decq    %rdi
        jnz     .Lloop
.Lret:
        ret
        .size   ni_flattening, .-ni_flattening


        .section .rodata
        .p2align 5
.Lc_abs: .quad   0x7fffffffffffffff
.Lc_eps: .double 1e-99
.Lc_085: .double 0.85
.Lc_010: .double 0.10
.Lc_1:   .double 1.0
.Lc_075: .double 0.75
.Lc_050: .double 0.50
.Lc_0:   .double 0.0

        .section .note.GNU-stack,"",@progbits
