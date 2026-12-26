/*
 * ni_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64 ABI:   rdi = n,  rsi = q,  rdx = flat
 *
 * q[7*(i+2)+v] holds value v of cell i, v = 0..6:
 *   0 density, 1 x-velocity, 2 y-velocity, 3 z-velocity,
 *   4 pressure, 5 gamma, 6 internal energy
 *
 * Base address of cell i:   B_i = q + 56*i + 112
 * (7 doubles = 56 bytes per cell; cells -2 .. n+1 are present)
 *
 * Per cell i:
 *   dp = |p[i+1] - p[i-1]|
 *   b  = dp / max(1e-99, |p[i+2] - p[i-2]|)
 *   Z  = dp / (gamma[i] * p[i])
 *   a  = max(0, min(1, (0.85 - b) / (0.85 - 0.75)))
 *   s  = min(1, (0.75 - Z) / (0.75 - 0.25))
 *   f  = (u[i+1] < u[i]) ? max(a, s) : 1.0        (s clamped to [0,1], which
 *                                                  is equivalent because a >= 0)
 */

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        testq   %rdi, %rdi             /* n <= 0 -> nothing to do (n >= 1 anyway) */
        jle     .Ldone

        movq    %rdi, %r8              /* remaining cell counter        */
        leaq    112(%rsi), %rcx        /* rcx = base of cell 0          */
        movq    %rdx, %r9              /* r9  = flat cursor             */

        /* ---- constants (kept in high xmm registers) ---- */
        movsd   .Leta(%rip),  %xmm8    /* 1e-99                         */
        movsd   .Lc085(%rip), %xmm9    /* 0.85                          */
        movsd   .Lcdiv(%rip), %xmm10   /* fl(0.85 - 0.75) = 0x3FB999... */
        movsd   .Lc075(%rip), %xmm11   /* 0.75                          */
        movsd   .Lone(%rip),  %xmm12   /* 1.0                           */
        xorpd   %xmm13, %xmm13         /* 0.0                           */
        movsd   .Labs(%rip),  %xmm14   /* |x| mask                      */

        .p2align 4
.Lloop:
        /* dp = |p[i+1] - p[i-1]|                      -> xmm1 */
        movsd    -24(%rcx), %xmm0      /* p[i-1] */
        movsd     88(%rcx), %xmm1      /* p[i+1] */
        subsd    %xmm0, %xmm1
        andpd    %xmm14, %xmm1

        /* dd = |p[i+2] - p[i-2]|                      -> xmm3 */
        movsd    -80(%rcx), %xmm2      /* p[i-2] */
        movsd    144(%rcx), %xmm3      /* p[i+2] */
        subsd    %xmm2, %xmm3
        andpd    %xmm14, %xmm3

        /* b = dp / max(eta, dd)                       -> xmm5 */
        maxsd    %xmm8, %xmm3          /* xmm3 = max(dd, eta) */
        movapd   %xmm1, %xmm5
        divsd    %xmm3, %xmm5          /* b */

        /* Z = dp / (gamma[i] * p[i])                  -> xmm1 */
        movsd     32(%rcx), %xmm6      /* p[i]     */
        movsd     40(%rcx), %xmm7      /* gamma[i] */
        mulsd    %xmm6, %xmm7
        divsd    %xmm7, %xmm1          /* Z */

        /* a = max(0, min(1, (0.85-b)/(0.85-0.75)))    -> xmm0 */
        movapd   %xmm9, %xmm0
        subsd    %xmm5, %xmm0          /* 0.85 - b */
        divsd    %xmm10, %xmm0         /* / (0.85 - 0.75) */
        minsd    %xmm12, %xmm0         /* min with 1 */
        maxsd    %xmm13, %xmm0         /* max with 0 */

        /* s = (0.75-Z)/0.5  clamped to [0,1]          -> xmm3 */
        movapd   %xmm11, %xmm3
        subsd    %xmm1, %xmm3          /* 0.75 - Z */
        addsd    %xmm3, %xmm3          /* / 0.5    */
        minsd    %xmm12, %xmm3
        maxsd    %xmm13, %xmm3

        /* candidate = max(a, s) */
        maxsd    %xmm3, %xmm0

        /* u[i+1] < u[i]  ?  keep candidate  :  1.0 */
        movsd     64(%rcx), %xmm1      /* u[i+1] */
        movsd      8(%rcx), %xmm2      /* u[i]   */
        comisd   %xmm1, %xmm2          /* flags of (u[i] ? u[i+1]) */
        ja       .Lkeep                /* u[i] > u[i+1] <=> u[i+1] < u[i] */
        movapd   %xmm12, %xmm0         /* otherwise f = 1 */
.Lkeep:
        movsd    %xmm0, (%r9)          /* flat[i] */

        addq     $8, %r9
        addq     $56, %rcx
        decq     %r8
        jnz      .Lloop

.Ldone:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .align 8
.Leta:  .double 1e-99
.Lc085: .quad   0x3FEB333333333333     /* 0.85              */
.Lcdiv: .quad   0x3FB9999999999998     /* fl(0.85 - 0.75)   */
.Lc075: .quad   0x3FE8000000000000     /* 0.75              */
.Lone:  .quad   0x3FF0000000000000     /* 1.0               */
.Labs:  .quad   0x7FFFFFFFFFFFFFFF     /* abs mask          */

        .section .note.GNU-stack,"",@progbits
