/* ni_flattening: per-cell flattening coefficient (call-id: 818031)
 *
 *   void ni_flattening(long n, const double *q, double *flat)
 *     rdi = n, rsi = q, rdx = flat
 *
 * Cell layout: 7 doubles per cell, cell i at q + 56*(i+2):
 *   +0 rho, +8 vx, +16 vy, +24 vz, +32 p, +40 gamma, +48 eint
 */

    .section .rodata
    .align 16
.Labsmask:                      /* |x| mask, both lanes            */
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Lnum:                          /* [0.85, 0.75]                    */
    .quad 0x3feb333333333333
    .quad 0x3fe8000000000000
.Lscale:                        /* [1/0.10, 1/0.50] = [10.0, 2.0]  */
    .quad 0x4024000000000000
    .quad 0x4000000000000000
.Lones:                         /* [1.0, 1.0]                      */
    .quad 0x3ff0000000000000
    .quad 0x3ff0000000000000
.Llower:                        /* [0.0, -inf]  (no lower clamp on z) */
    .quad 0x0000000000000000
    .quad 0xfff0000000000000
.Ltiny:                         /* 1e-99                           */
    .quad 0x2b2bff2ee48e0530

    .text
    .globl ni_flattening
    .type  ni_flattening, @function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Lret

    leaq    112(%rsi), %rax             /* rax -> cell 0 base      */
    vmovapd .Labsmask(%rip), %xmm7
    vmovsd  .Ltiny(%rip),    %xmm6      /* 1e-99 (low lane)        */
    vmovapd .Lnum(%rip),     %xmm8      /* [0.85, 0.75]            */
    vmovapd .Lscale(%rip),   %xmm9      /* [10.0, 2.0]             */
    vmovapd .Lones(%rip),    %xmm12     /* [1.0, 1.0]              */
    vmovapd .Llower(%rip),   %xmm13     /* [0.0, -inf]             */

    .align 16
.Lloop:
    /* d = |p(i+1) - p(i-1)| */
    vmovsd      88(%rax), %xmm0         /* p(i+1)                  */
    vsubsd     -24(%rax), %xmm0, %xmm0  /* - p(i-1)                */
    vandpd      %xmm7, %xmm0, %xmm0     /* d                       */

    /* denom = max(|p(i+2) - p(i-2)|, 1e-99) */
    vmovsd     144(%rax), %xmm1         /* p(i+2)                  */
    vsubsd     -80(%rax), %xmm1, %xmm1  /* - p(i-2)                */
    vandpd      %xmm7, %xmm1, %xmm1
    vmaxsd      %xmm6, %xmm1, %xmm1     /* denom                   */

    /* gamma(i) * p(i) */
    vmovsd      40(%rax), %xmm3
    vmulsd      32(%rax), %xmm3, %xmm3

    /* one packed divide yields [b, z] */
    vunpcklpd   %xmm3, %xmm1, %xmm1     /* [denom, gamma*p]        */
    vmovddup    %xmm0, %xmm0            /* [d, d]                  */
    vdivpd      %xmm1, %xmm0, %xmm2     /* [b, z]                  */

    /* [(0.85-b)/0.10, (0.75-z)/0.50], clamped */
    vsubpd      %xmm2, %xmm8, %xmm2
    vmulpd      %xmm9, %xmm2, %xmm2
    vminpd      %xmm12, %xmm2, %xmm2    /* both capped at 1        */
    vmaxpd      %xmm13, %xmm2, %xmm2    /* b-term floored at 0     */

    /* take the larger of the two terms (already <= 1, >= 0) */
    vunpckhpd   %xmm2, %xmm2, %xmm4
    vmaxsd      %xmm4, %xmm2, %xmm2

    /* select: only flatten when vx(i+1) < vx(i), else 1.0 */
    vmovsd      64(%rax), %xmm5         /* vx(i+1)                 */
    vcmpltsd     8(%rax), %xmm5, %xmm5  /* vx(i+1) < vx(i) ?       */
    vblendvpd   %xmm5, %xmm2, %xmm12, %xmm2

    vmovsd      %xmm2, (%rdx)

    addq        $56, %rax
    addq        $8, %rdx
    decq        %rdi
    jne         .Lloop

.Lret:
    ret
    .size ni_flattening, .-ni_flattening
    .section .note.GNU-stack,"",@progbits
