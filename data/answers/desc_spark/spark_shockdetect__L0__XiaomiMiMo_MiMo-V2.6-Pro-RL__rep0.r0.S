/*
 * spark_shockdetect.S
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * System V AMD64:  rdi = n,  rsi = q,  xmm0 = tiny,  rdx = shock
 *
 * q holds n+2 cells (indices -1 .. n), 7 doubles per cell (56 bytes):
 *   DENS 0, VELX 8, VELY 16, VELZ 24, PRES 32, GAMC 40, RHOE 48
 *
 * Registers used while looping:
 *   rdi            loop counter (n down to 1)
 *   rsi            base pointer q (unchanged)
 *   rcx            pointer to cell i+1
 *   rdx            pointer to shock[i]
 *   xmm0           tiny
 *   xmm1/xmm2/xmm3 c[i-1], c[i], c[i+1]
 *   xmm4/xmm5/xmm6 p[i-1], p[i], p[i+1]
 *   xmm7/xmm8/xmm9 u[i-1], u[i], u[i+1]
 *   xmm14          0.5
 *   xmm15          -0.1
 *   xmm10..xmm12   scratch
 */

    .text

    /* CELLDATA ptr, rc, rp, ru
     *   rc <- sound speed  sqrt(gamma*p / (rho > tiny ? rho : tiny))
     *   rp <- pressure
     *   ru <- x-velocity
     *   clobbers xmm10
     */
    .macro  CELLDATA ptr, rc, rp, ru
    movsd   0(\ptr),  \rc            /* density                           */
    maxsd   %xmm0,   \rc            /* rho > tiny ? rho : tiny            */
    movsd  32(\ptr), \rp            /* pressure                           */
    movsd   8(\ptr),  \ru            /* x-velocity                         */
    movsd  40(\ptr), %xmm10        /* gamma                              */
    mulsd   \rp,     %xmm10        /* gamma * pressure                   */
    divsd   \rc,     %xmm10        /* / (rho clamped by tiny)            */
    sqrtsd  %xmm10,  \rc            /* sound speed                        */
    .endm

    .globl  spark_shockdetect
    .type   spark_shockdetect, @function
spark_shockdetect:

    movsd   .LC5(%rip),   %xmm14   /* 0.5   */
    movsd   .LCm01(%rip), %xmm15   /* -0.1  */

    /* first window: cells -1, 0, 1 */
    CELLDATA %rsi, %xmm1, %xmm4, %xmm7    /* cell -1 : c[-1], p[-1], u[-1] */
    leaq     56(%rsi), %rax
    CELLDATA %rax, %xmm2, %xmm5, %xmm8    /* cell  0 : c[ 0], p[ 0], u[ 0] */
    leaq    112(%rsi), %rcx               /* &cell 1                        */

.Lloop:
    /* cell i+1 : c[i+1], p[i+1], u[i+1] */
    CELLDATA %rcx, %xmm3, %xmm6, %xmm9

    /* gradp = | 0.5 * (p[i+1] - p[i-1]) | */
    movapd  %xmm6, %xmm11
    subsd   %xmm4, %xmm11
    mulsd   %xmm14, %xmm11
    andpd   .LCabs(%rip), %xmm11

    /* divv = 0.5 * (u[i+1] - u[i-1]) */
    movapd  %xmm9, %xmm12
    subsd   %xmm7, %xmm12
    mulsd   %xmm14, %xmm12

    /* minp = min(p[i-1], p[i], p[i+1]) ; minc = min(c[i-1], c[i], c[i+1]) */
    minsd   %xmm5, %xmm4
    minsd   %xmm6, %xmm4
    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1

    /* -(0.1 * minc) >= divv   (xmm15 = -0.1) */
    mulsd   %xmm15, %xmm1
    ucomisd %xmm12, %xmm1
    setae   %r8b

    /* gradp >= 0.5 * minp */
    mulsd   %xmm14, %xmm4
    ucomisd %xmm4, %xmm11
    setae   %r9b

    andb    %r9b, %r8b
    movzbl  %r8b, %eax
    movq    %rax, (%rdx)          /* shock[i] = 0 or 1 */

    /* slide the 3-cell window: (i-1,i,i+1) -> (i,i+1,i+2) */
    movapd  %xmm2, %xmm1
    movapd  %xmm3, %xmm2
    movapd  %xmm5, %xmm4
    movapd  %xmm6, %xmm5
    movapd  %xmm8, %xmm7
    movapd  %xmm9, %xmm8

    addq    $56, %rcx             /* next cell i+1 */
    addq    $8,  %rdx             /* next shock[i] */
    decq    %rdi
    jne     .Lloop

    ret

    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 8
.LC5:
    .quad   0x3fe0000000000000     /*  0.5  */
.LCm01:
    .quad   0xbfb999999999999a     /* -0.1  */
    .align 16
.LCabs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
