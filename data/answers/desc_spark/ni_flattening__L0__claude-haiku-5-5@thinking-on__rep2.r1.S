/*
 * ni_flattening: x86-64 GNU as (AT&T), System V ABI, SSE2 only.
 *   void ni_flattening(long n, const double *q, double *flat)
 *
 * Register use:
 *   rdi = n, rsi = q (unused after setup), rdx = flat output pointer
 *   r8  = pointer to primitive record of cell i (q + 56*(i+2))
 *   rcx = loop counter i
 *
 * Neighbour cell i+k is at byte offset 56*k from r8, and variable v
 * is at byte offset 8*v within a cell.
 *
 * minsd/maxsd operand order is chosen so that they reproduce the C
 * ternaries exactly, including NaN behaviour:
 *   minsd src, dst -> dst < src ? dst : src
 *   maxsd src, dst -> dst > src ? dst : src
 */

    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    leaq    112(%rsi), %r8          /* cell 0 record: q + 7*2*8 */
    xorl    %ecx, %ecx

    movsd   .LCone(%rip), %xmm8     /* 1.0 */
    movsd   .LCzero(%rip), %xmm9    /* 0.0 */
    movsd   .LCtiny(%rip), %xmm10   /* 1e-99 */
    movsd   .LC085(%rip), %xmm11    /* 0.85 */
    movsd   .LC010(%rip), %xmm12    /* 0.10 */
    movsd   .LC075(%rip), %xmm13    /* 0.75 */
    movsd   .LC050(%rip), %xmm14    /* 0.50 */
    movsd   .LCsign(%rip), %xmm15   /* sign-bit mask */

.Lloop:
    /* dp = |P(i+1) - P(i-1)|; PRES is at offset 32 */
    movsd   56+32(%r8), %xmm0
    subsd   -56+32(%r8), %xmm0
    movapd  %xmm0, %xmm1
    cmpltsd %xmm9, %xmm1            /* mask = (dp < 0) */
    andpd   %xmm15, %xmm1
    xorpd   %xmm1, %xmm0            /* dp = |dp| */

    /* dp2 = |P(i+2) - P(i-2)| */
    movsd   112+32(%r8), %xmm2
    subsd   -112+32(%r8), %xmm2
    movapd  %xmm2, %xmm1
    cmpltsd %xmm9, %xmm1
    andpd   %xmm15, %xmm1
    xorpd   %xmm1, %xmm2            /* dp2 = |dp2| */
    maxsd   %xmm10, %xmm2           /* dp2 = dp2 > 1e-99 ? dp2 : 1e-99 */

    /* b = dp / dp2 */
    movapd  %xmm0, %xmm3
    divsd   %xmm2, %xmm3            /* xmm3 = b */

    /* z = dp / (GAMC * PRES); GAMC at offset 40 */
    movsd   40(%r8), %xmm4
    mulsd   32(%r8), %xmm4
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5            /* xmm5 = z */

    /* a = (0.85 - b) / 0.10, clamped to [0, 1] */
    movapd  %xmm11, %xmm6
    subsd   %xmm3, %xmm6
    divsd   %xmm12, %xmm6
    minsd   %xmm8, %xmm6            /* a = a < 1 ? a : 1 */
    maxsd   %xmm9, %xmm6            /* a = a > 0 ? a : 0 */

    /* if (VELX(i+1) < VELX(i)), i.e. VELX(i) > VELX(i+1); VELX at offset 8 */
    movsd   8(%r8), %xmm7
    ucomisd 56+8(%r8), %xmm7
    jbe     .Lf_one                 /* unordered also takes this path */

    /* fz = (0.75 - z) / 0.50, clamped to <= 1 */
    movapd  %xmm13, %xmm7
    subsd   %xmm5, %xmm7
    divsd   %xmm14, %xmm7
    minsd   %xmm8, %xmm7            /* fz = fz < 1 ? fz : 1 */

    /* f = a > fz ? a : fz, then f = f < 1 ? f : 1 */
    maxsd   %xmm7, %xmm6
    minsd   %xmm8, %xmm6
    jmp     .Lstore

.Lf_one:
    movapd  %xmm8, %xmm6            /* f = 1.0 */

.Lstore:
    movsd   %xmm6, (%rdx)

    addq    $56, %r8
    addq    $8, %rdx
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
.LCone:  .double 1.0
.LCzero: .double 0.0
.LCtiny: .double 1e-99
.LC085:  .double 0.85
.LC010:  .double 0.10
.LC075:  .double 0.75
.LC050:  .double 0.50
.LCsign: .quad   0x8000000000000000

    .section .note.GNU-stack,"",@progbits
