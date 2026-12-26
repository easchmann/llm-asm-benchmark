/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * rdi = n, rsi = q, rdx = flat
 * Q(i, v) = q[7*(i+2)+v];  cell stride = 56 bytes.
 * rsi is advanced to point at cell i's base: q + 56*(i+2).
 * Offsets relative to that base:
 *   Q(i-2,PRES): -80    Q(i-1,PRES): -24    Q(i,VELX): +8
 *   Q(i,  PRES): +32    Q(i,  GAMC): +40    Q(i+1,VELX): +64
 *   Q(i+1,PRES): +88    Q(i+2,PRES): +144
 */
    .text
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    leaq    112(%rsi), %rsi         /* base of cell 0: q + 7*2*8 */
    xorl    %ecx, %ecx              /* i = 0 */
    movapd  .LCabsm(%rip), %xmm15   /* sign-bit mask */
    movsd   .LCtiny(%rip), %xmm14   /* 1e-99 */
    movsd   .LC085(%rip), %xmm13    /* 0.85  */
    movsd   .LC010(%rip), %xmm12    /* 0.10  */
    movsd   .LC100(%rip), %xmm11    /* 1.0   */
    movsd   .LC075(%rip), %xmm10    /* 0.75  */
    movsd   .LC050(%rip), %xmm9     /* 0.50  */
    xorpd   %xmm8, %xmm8            /* 0.0   */

.Lloop:
    /* dp = |Q(i+1,PRES) - Q(i-1,PRES)| */
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    andpd   %xmm15, %xmm0
    /* dp2 = |Q(i+2,PRES) - Q(i-2,PRES)| */
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   %xmm15, %xmm1
    /* denom = dp2 > 1e-99 ? dp2 : 1e-99 */
    maxsd   %xmm14, %xmm1
    /* b = dp / denom */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    /* z = dp / (Q(i,GAMC) * Q(i,PRES)) */
    movsd   40(%rsi), %xmm3
    mulsd   32(%rsi), %xmm3
    divsd   %xmm3, %xmm0            /* xmm0 = z */
    /* a = (0.85 - b) / 0.10, clamped to [0,1] */
    movapd  %xmm13, %xmm4
    subsd   %xmm2, %xmm4
    divsd   %xmm12, %xmm4
    minsd   %xmm11, %xmm4           /* a = a < 1.0 ? a : 1.0 */
    maxsd   %xmm8,  %xmm4           /* a = a > 0.0 ? a : 0.0 */
    /* if (Q(i+1,VELX) < Q(i,VELX)) ...  (NaN -> condition false) */
    movsd   64(%rsi), %xmm5
    ucomisd 8(%rsi), %xmm5
    jp      .Lfallback              /* unordered: C comparison is false */
    jb      .Lfz                    /* less: compute fz branch */
.Lfallback:
    movapd  %xmm11, %xmm4           /* f = 1.0 */
    jmp     .Lstore
.Lfz:
    /* fz = (0.75 - z) / 0.50, clamped above by 1 */
    movapd  %xmm10, %xmm6
    subsd   %xmm0, %xmm6
    divsd   %xmm9, %xmm6
    minsd   %xmm11, %xmm6           /* fz = fz < 1.0 ? fz : 1.0 */
    maxsd   %xmm6, %xmm4            /* f = a > fz ? a : fz */
.Lstore:
    minsd   %xmm11, %xmm4           /* flat[i] = f < 1.0 ? f : 1.0 */
    movsd   %xmm4, (%rdx,%rcx,8)
    addq    $56, %rsi               /* next cell */
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.LCabsm:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LCtiny:
    .double 1e-99
.LC085:
    .double 0.85
.LC010:
    .double 0.1
.LC100:
    .double 1.0
.LC075:
    .double 0.75
.LC050:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
