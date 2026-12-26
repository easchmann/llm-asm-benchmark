/* spark_flattening(long n, const double *q, double *flat)
 *
 * rdi = n, rsi = q, rdx = flat   (System V AMD64)
 *
 * Cell c (c = -3 .. n+2) occupies q[7*(c+3) .. 7*(c+3)+6]:
 *   +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e
 * Cell 0 base address = q + 168 bytes.  Cell stride = 56 bytes.
 *
 * For each i in [0,n):
 *   for j = i-1, i, i+1:
 *     dP   = |p[j+1] - p[j-1]|
 *     b    = dP / max(eta, |p[j+2] - p[j-2]|),  eta = 1e-99
 *     Z    = dP / (gamma[j]*p[j])
 *     a    = max(0, min(1, (0.85 - b)/(0.85 - 0.75)))
 *     f    = (u[j+1] < u[j-1]) ? max(a, min(1,(0.75-Z)/(0.75-0.25))) : 1
 *   flat[i] = min(f[i-1], f[i], f[i+1])
 *
 * Uses only SSE2 scalar instructions; no calls; no callee-saved regs.
 */

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* Computes f_j and leaves it in xmm3.
 * \D = byte offset of cell j's base relative to rax (cell i's base).
 * Clobbers xmm0-xmm3, xmm5-xmm7.  Constants in xmm8-xmm15. */
.macro FLATF D
    movsd   \D+88(%rax),  %xmm0     /* p[j+1] */
    subsd   \D-24(%rax),  %xmm0     /* p[j+1] - p[j-1] */
    andpd   %xmm15, %xmm0           /* dP = |.| */
    movsd   \D+144(%rax), %xmm1     /* p[j+2] */
    subsd   \D-80(%rax),  %xmm1     /* p[j+2] - p[j-2] */
    andpd   %xmm15, %xmm1           /* |.| */
    maxsd   %xmm8,  %xmm1           /* max(eta, .) */
    movsd   %xmm0,  %xmm2
    divsd   %xmm1,  %xmm2           /* b = dP / max(eta, .) */
    movsd   %xmm9,  %xmm3           /* 0.85 */
    subsd   %xmm2,  %xmm3           /* 0.85 - b */
    divsd   %xmm10, %xmm3           /* /(0.85-0.75) */
    minsd   %xmm13, %xmm3           /* min(1, .) */
    maxsd   %xmm14, %xmm3           /* a = max(0, .) */
    movsd   \D+40(%rax),  %xmm1     /* gamma[j] */
    mulsd   \D+32(%rax),  %xmm1     /* gamma[j]*p[j] */
    movsd   %xmm0,  %xmm5
    divsd   %xmm1,  %xmm5           /* Z = dP/(gamma*p) */
    movsd   %xmm11, %xmm6           /* 0.75 */
    subsd   %xmm5,  %xmm6           /* 0.75 - Z */
    divsd   %xmm12, %xmm6           /* /(0.75-0.25) */
    minsd   %xmm13, %xmm6           /* min(1, .) */
    maxsd   %xmm6,  %xmm3           /* max(a, .) */
    movsd   \D+64(%rax),  %xmm5     /* u[j+1] */
    cmpltsd \D-48(%rax),  %xmm5     /* mask = (u[j+1] < u[j-1]) */
    andpd   %xmm5,  %xmm3           /* steepened value or 0 */
    andnpd  %xmm13, %xmm5           /* 1.0 where mask false */
    orpd    %xmm5,  %xmm3           /* f_j */
.endm

spark_flattening:
    movsd   .Leta(%rip), %xmm8      /* eta = 1e-99 */
    movsd   .Lc85(%rip), %xmm9      /* 0.85 */
    movsd   .Lc85(%rip), %xmm10
    subsd   .Lc75(%rip), %xmm10     /* 0.85 - 0.75 (exact, as C folds it) */
    movsd   .Lc75(%rip), %xmm11     /* 0.75 */
    movsd   .Lc50(%rip), %xmm12     /* 0.75 - 0.25 = 0.5 */
    movsd   .Cone(%rip), %xmm13     /* 1.0 */
    xorpd   %xmm14, %xmm14          /* 0.0 */
    movsd   .Labs(%rip), %xmm15     /* abs mask */
    leaq    168(%rsi), %rax         /* base of cell 0 */
    xorl    %ecx, %ecx              /* i = 0 */
.Li_loop:
    FLATF   -56                     /* f_{i-1} */
    movaps  %xmm3, %xmm4
    FLATF   0                       /* f_i */
    minsd   %xmm3, %xmm4
    FLATF   56                      /* f_{i+1} */
    minsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdx,%rcx,8)    /* flat[i] */
    addq    $56, %rax
    addq    $1, %rcx
    cmpq    %rcx, %rdi
    jne     .Li_loop
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.Leta:  .double 1e-99
.Lc85:  .double 0.85
.Lc75:  .double 0.75
.Lc50:  .double 0.5
.Cone:  .double 1.0
.Labs:  .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
