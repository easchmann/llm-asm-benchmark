/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * System V AMD64: rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q holds n+2 cells (numbered -1 .. n), 7 doubles per cell (56 bytes):
 *     [0] density   [1] x-velocity  [2] y-velocity [3] z-velocity
 *     [4] pressure  [5] gamma       [6] internal energy per unit volume
 * Cell j is stored at q + 56*(j+1), i.e. the value v of cell j is q[7*(j+1)+v].
 *
 * shock[i] = 1  iff
 *     0.5*|p(i+1)-p(i-1)|          >= 0.5*min{p(i-1),p(i),p(i+1)}
 *     0.5*(u(i+1)-u(i-1))          <= -0.1*min{c(i-1),c(i),c(i+1)}
 * with c = sqrt(gamma * p / max(rho, tiny)).
 *
 * In the loop rsi points at cell i-1 (entry offset 0), so cell i is at 56(%rsi)
 * and cell i+1 at 112(%rsi).
 *
 * xmm8  = 0.5            xmm9  = -0.1        xmm10 = |.| mask
 * xmm11 = tiny           xmm12 = c(i-1)      xmm13 = c(i)
 * (c(i-1) and c(i) are kept between iterations so only one division/square root
 *  per cell is performed.)
 */

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
    .p2align 4
spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone

    movsd   .Lc_half(%rip), %xmm8        /* 0.5 */
    movsd   .Lc_m10(%rip),  %xmm9        /* -0.1 */
    movsd   .Lc_abs(%rip),  %xmm10       /* 0x7fffffffffffffff */
    movapd  %xmm0,          %xmm11       /* tiny */

    /* sound speed of cell -1 (cell base = q) */
    movsd   0(%rsi),   %xmm4             /* rho */
    maxsd   %xmm11,    %xmm4             /* denom = max(rho, tiny) */
    movsd   40(%rsi),  %xmm12            /* gamma */
    mulsd   32(%rsi),  %xmm12            /* gamma * p */
    divsd   %xmm4,     %xmm12            /* gamma * p / denom */
    sqrtsd  %xmm12,    %xmm12            /* c(-1) */

    /* sound speed of cell 0 (cell base = q + 56) */
    movsd   56(%rsi),  %xmm5             /* rho */
    maxsd   %xmm11,    %xmm5             /* max(rho, tiny) */
    movsd   96(%rsi),  %xmm13            /* gamma */
    mulsd   88(%rsi),  %xmm13            /* gamma * p */
    divsd   %xmm5,     %xmm13
    sqrtsd  %xmm13,    %xmm13            /* c(0) */

    .p2align 4
.Lloop:
    /* ---------- pressures p(i-1), p(i), p(i+1) ---------- */
    movsd   32(%rsi),  %xmm1             /* p(i-1) */
    movsd   88(%rsi),  %xmm2             /* p(i)   */
    movsd   144(%rsi), %xmm3             /* p(i+1) */

    /* lhs1 = 0.5*|p(i+1) - p(i-1)| */
    movapd  %xmm3,     %xmm4
    subsd   %xmm1,     %xmm4             /* p(i+1) - p(i-1) */
    andpd   %xmm10,    %xmm4             /* |...| */
    mulsd   %xmm8,     %xmm4             /* * 0.5 */

    /* rhs1 = 0.5*min(p(i-1),p(i),p(i+1)) */
    movapd  %xmm1,     %xmm5
    minsd   %xmm2,     %xmm5
    minsd   %xmm3,     %xmm5
    mulsd   %xmm8,     %xmm5

    /* cond1 = (lhs1 >= rhs1) */
    comisd  %xmm5,     %xmm4             /* flags from lhs1 - rhs1 */
    setae   %al

    /* ---------- x-velocity difference ---------- */
    movsd   120(%rsi), %xmm6             /* u(i+1) */
    subsd   8(%rsi),   %xmm6             /* u(i+1) - u(i-1) */
    mulsd   %xmm8,     %xmm6             /* lhs2 = 0.5*du */

    /* ---------- sound speed of cell i+1 ---------- */
    movsd   112(%rsi), %xmm7             /* rho(i+1) */
    maxsd   %xmm11,    %xmm7             /* max(rho, tiny) */
    movsd   152(%rsi), %xmm14            /* gamma(i+1) */
    mulsd   %xmm3,     %xmm14            /* gamma * p(i+1) */
    divsd   %xmm7,     %xmm14            /* / max(rho, tiny) */
    sqrtsd  %xmm14,    %xmm14            /* c(i+1) */

    /* rhs2 = -0.1*min(c(i-1),c(i),c(i+1)) */
    movapd  %xmm12,    %xmm15
    minsd   %xmm13,    %xmm15
    minsd   %xmm14,    %xmm15
    mulsd   %xmm9,     %xmm15

    /* cond2 = (lhs2 <= rhs2) */
    comisd  %xmm6,     %xmm15            /* flags from rhs2 - lhs2 */
    setae   %cl

    /* keep the two newest sound speeds for the next iteration */
    movapd  %xmm13,    %xmm12            /* c(i-1) <- c(i)   */
    movapd  %xmm14,    %xmm13            /* c(i)   <- c(i+1) */

    /* shock[i] = cond1 && cond2 */
    andb    %cl,       %al
    movzbl  %al,       %eax
    movq    %rax,      (%rdx)

    addq    $56,       %rsi              /* next cell i-1 */
    addq    $8,        %rdx              /* next shock[i] */
    decq    %rdi
    jne     .Lloop

.Ldone:
    ret
    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.Lc_half:
    .double 0.5
.Lc_m10:
    .double -0.1
.Lc_abs:
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
