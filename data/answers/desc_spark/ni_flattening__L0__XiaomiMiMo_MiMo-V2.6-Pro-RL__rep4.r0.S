/*
 * void ni_flattening(long n, const double *q, double *flat);
 *
 * x86-64 System V, GNU assembler (AT&T syntax).
 * Uses 128-bit VEX (AVX) scalar / packed operations only.
 * No calls, no AVX-512, no assumptions on n.
 *
 * Data layout of q (7 doubles per cell, cells -2 .. n+1):
 *   Q(i,v) = q[7*(i+2)+v]
 *   byte offset of Q(i,v) from q = 56*i + 8*v + 144
 * so, relative to pp = &Q(i,PRES) (i.e. q + 144 + 56*i):
 *   P(i-2) = pp-112    Vx(i)   = pp-24
 *   P(i-1) = pp-56     G(i)    = pp+8      (GAMC, right after PRES)
 *   P(i)   = pp        Vx(i+1) = pp+32
 *   P(i+1) = pp+56
 *   P(i+2) = pp+112
 *
 * Numeric notes (for bit-exact agreement with the C reference):
 *   - divisions are kept as divisions (divsd), except (x)/0.50 which is
 *     replaced by x+x (identical result in IEEE-754, 0.5 is a power of two);
 *   - min/max are done with minsd/maxsd, whose tie / NaN behaviour matches
 *     the `a < b ? a : b` / `a > b ? a : b` ternaries of the C code;
 *   - the final result is assembled branchlessly:
 *        flat[i] = min( cond ? max(a,fz) : +inf , 1.0 )
 *     which is exactly the C code (f <= 1 whenever cond holds).
 *
 * All instructions are VEX-encoded, therefore upper YMM halves are cleared
 * automatically and vzeroupper is not needed.
 */

        .text
        .p2align 4
        .globl  ni_flattening
        .type   ni_flattening, @function
ni_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        testq   %rdi, %rdi
        jle     .Lreturn

        movq    %rdi, %rcx              /* remaining cells */
        leaq    144(%rsi), %rax         /* pp = &Q(0,PRES) */

        vmovsd  .Lone(%rip), %xmm0      /* 1.0                       */
        vmovupd .Labs(%rip), %xmm1      /* |.| mask (both halves)    */
        vmovupd .Linf(%rip), %xmm2      /* +inf, used as "else 1.0"  */

        .p2align 4
.Lloop:
        /* ---------------- per-cell loads ---------------- */
        vmovsd  -112(%rax), %xmm3       /* P(i-2) */
        vmovsd   -56(%rax), %xmm4       /* P(i-1) */
        vmovsd     0(%rax), %xmm5       /* P(i)   */
        vmovsd     8(%rax), %xmm6       /* G(i)   */
        vmovsd    56(%rax), %xmm7       /* P(i+1) */
        vmovsd   112(%rax), %xmm8       /* P(i+2) */

        /* dp  = |P(i+1) - P(i-1)| ; dp2 = |P(i+2) - P(i-2)| */
        vsubsd  %xmm4, %xmm7, %xmm9            /* P(i+1) - P(i-1) */
        vandpd  %xmm1, %xmm9, %xmm9
        vsubsd  %xmm3, %xmm8, %xmm10           /* P(i+2) - P(i-2) */
        vandpd  %xmm1, %xmm10, %xmm10

        /* b = dp / (dp2 > 1e-99 ? dp2 : 1e-99) */
        vmaxsd  .Le99(%rip), %xmm10, %xmm10    /* den = max(dp2, 1e-99) */
        vdivsd  %xmm10, %xmm9,  %xmm11         /* b   = dp / den        */

        /* z = dp / (G(i) * P(i)) */
        vmulsd  %xmm5, %xmm6, %xmm12           /* G(i)*P(i) */
        vdivsd  %xmm12, %xmm9, %xmm12          /* z = dp/(G*P) */

        /* a = clamp01( (0.85 - b) / 0.10 ) */
        vmovsd  .L085(%rip), %xmm13
        vsubsd  %xmm11, %xmm13, %xmm13         /* 0.85 - b       */
        vdivsd  .L010(%rip), %xmm13, %xmm13    /* / 0.10         */
        vminsd  %xmm0, %xmm13, %xmm13          /* min(a, 1.0)    */
        vmaxsd  .L0(%rip), %xmm13, %xmm13      /* max(a, 0.0)    */

        /* fz = min( (0.75 - z) / 0.50 , 1.0 ) ;  x/0.50 == x+x */
        vmovsd  .L075(%rip), %xmm14
        vsubsd  %xmm12, %xmm14, %xmm14         /* 0.75 - z       */
        vaddsd  %xmm14, %xmm14, %xmm14         /* * 2 (exact)    */
        vminsd  %xmm0, %xmm14, %xmm14          /* min(fz, 1.0)   */

        /* f = (a > fz) ? a : fz */
        vmaxsd  %xmm14, %xmm13, %xmm13

        /* cond = Q(i+1,VELX) < Q(i,VELX) */
        vmovsd  -24(%rax), %xmm15              /* Vx(i)   */
        vmovsd   32(%rax), %xmm7               /* Vx(i+1) (xmm7 unused now) */
        vcmpltsd %xmm15, %xmm7, %xmm7          /* mask = (Vx(i+1) < Vx(i)) */

        /* out = cond ? f : 1.0 */
        vandpd  %xmm7, %xmm13, %xmm13          /* mask  & f    */
        vandnpd %xmm2, %xmm7, %xmm7            /* ~mask & +inf */
        vorpd   %xmm7, %xmm13, %xmm13          /* select       */
        vminsd  %xmm0, %xmm13, %xmm13          /* min(.., 1.0) */

        vmovsd  %xmm13, (%rdx)                 /* flat[i] = out */

        addq    $56, %rax                      /* next P(i)      */
        addq    $8,  %rdx                      /* next flat[i]   */
        decq    %rcx
        jnz     .Lloop
.Lreturn:
        ret
        .size   ni_flattening, .-ni_flattening

        .section .rodata
        .p2align 4
.Labs:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Linf:  .quad 0x7ff0000000000000, 0x7ff0000000000000
        .p2align 3
.Lone:  .double 1.0
.L0:    .double 0.0
.L085:  .double 0.85
.L075:  .double 0.75
.L010:  .double 0.10
.Le99:  .double 1e-99
