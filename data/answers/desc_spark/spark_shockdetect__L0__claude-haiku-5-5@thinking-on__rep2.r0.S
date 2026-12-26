/* spark_shockdetect: x86-64 SysV, GNU as (AT&T syntax), SSE2 scalar code.
 *
 * Arguments:
 *   rdi = n
 *   rsi = q      (7 doubles per cell, cells -1..n, Q(i,v) = q[7*(i+1)+v])
 *   xmm0 = tiny
 *   rdx = shock  (n longs)
 *
 * Register use:
 *   r10  = &Q(i,0) = q + 56*(i+1)
 *   r8   = i
 *   rdi  = n (read-only)
 *   xmm15 = tiny
 *   xmm8 = minp, xmm9 = minc
 *
 * The min/max operations use MINSD/MAXSD with operand order chosen to
 * reproduce the C ternaries exactly, including NaN and signed-zero behaviour.
 */

    .text
    .globl  spark_shockdetect
    .type   spark_shockdetect, @function

/* CELL o : accumulate minp and minc over the cell at byte offset o from r10 */
.macro CELL o
    movsd   \o+0(%r10), %xmm1        /* r = density                  */
    maxsd   %xmm15, %xmm1            /* denom = (r > tiny) ? r : tiny */
    movsd   \o+40(%r10), %xmm2       /* gamma                        */
    mulsd   \o+32(%r10), %xmm2       /* gamma * p                    */
    divsd   %xmm1, %xmm2             /* gamma * p / denom            */
    sqrtsd  %xmm2, %xmm2             /* c                            */
    minsd   %xmm2, %xmm9             /* minc = (minc < c) ? minc : c */
    movsd   \o+32(%r10), %xmm3       /* p                            */
    minsd   %xmm3, %xmm8             /* minp = (minp < p) ? minp : p */
.endm

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Lret

    movapd  %xmm0, %xmm15            /* tiny */
    leaq    56(%rsi), %r10           /* &Q(0,0) */
    xorl    %r8d, %r8d               /* i = 0 */

.Lloop:
    movsd   .LDBLMAX(%rip), %xmm8    /* minp = DBL_MAX */
    movapd  %xmm8, %xmm9             /* minc = DBL_MAX */

    CELL    -56                      /* cell i-1 */
    CELL    0                        /* cell i   */
    CELL    56                       /* cell i+1 */

    /* divv = 0.5 * (vx[i+1] - vx[i-1]) */
    movsd   56+8(%r10), %xmm4
    subsd   -56+8(%r10), %xmm4
    mulsd   .LHALF(%rip), %xmm4

    /* gradp = |0.5 * (p[i+1] - p[i-1])| */
    movsd   56+32(%r10), %xmm6
    subsd   -56+32(%r10), %xmm6
    mulsd   .LHALF(%rip), %xmm6
    pcmpeqd %xmm7, %xmm7
    psrlq   $1, %xmm7                /* 0x7FFF...FFFF */
    andpd   %xmm7, %xmm6             /* fabs */

    /* 0.5 * minp */
    mulsd   .LHALF(%rip), %xmm8

    /* -(0.1 * minc) */
    mulsd   .LC01(%rip), %xmm9
    pcmpeqd %xmm7, %xmm7
    psllq   $63, %xmm7               /* 0x8000...0000 */
    xorpd   %xmm7, %xmm9

    /* shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv) */
    xorl    %ecx, %ecx
    ucomisd %xmm8, %xmm6             /* gradp ? 0.5*minp  */
    jb      .Lstore                  /* CF=1: less or unordered -> 0 */
    ucomisd %xmm4, %xmm9             /* -(0.1*minc) ? divv */
    jb      .Lstore
    movl    $1, %ecx
.Lstore:
    movq    %rcx, (%rdx,%r8,8)

    addq    $56, %r10
    incq    %r8
    cmpq    %rdi, %r8
    jne     .Lloop

.Lret:
    ret

    .size   spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align  8
.LHALF:
    .double 0.5
.LC01:
    .double 0.1
.LDBLMAX:
    .quad   0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
