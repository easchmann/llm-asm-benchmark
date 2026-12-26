/* call-id: 323722 */
/* void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp);
 *
 * SysV AMD64 ABI argument mapping:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 */

    .section .rodata
    .align 8
C_TWO:      .double 2.0
C_THREE:    .double 3.0
C_FOUR:     .double 4.0
C_FIVE:     .double 5.0
C_SEVEN:    .double 7.0
C_ELEVEN:   .double 11.0
C_SIXTH:    .double 0.16666666666666666
C_1312:     .double 1.0833333333333333
C_QUARTER:  .double 0.25
C_ONE:      .double 1.0
C_EPS:      .double 1e-36
C_PT1:      .double 0.1
C_PT6:      .double 0.6
C_PT3:      .double 0.3
    .align 16
C_ABSMASK:  .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff

    .text

/* ---- macro: process one variable at byte offset \off (0..48) ----
 * On entry:
 *   %r10 = pointer such that s0 is at \off(%r10)
 *   %r11 = pointer to flat[i]
 *   %r12 = qm output row pointer
 *   %r13 = qp output row pointer
 */
.macro DOVAR off
    movsd   \off(%r10), %xmm0
    movsd   56+\off(%r10), %xmm1
    movsd   112+\off(%r10), %xmm2
    movsd   168+\off(%r10), %xmm3
    movsd   224+\off(%r10), %xmm4

    /* b1 */
    movsd   %xmm0, %xmm8
    subsd   %xmm1, %xmm8
    subsd   %xmm1, %xmm8
    addsd   %xmm2, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   C_THREE(%rip), %xmm9
    movsd   %xmm1, %xmm10
    mulsd   C_FOUR(%rip), %xmm10
    subsd   %xmm10, %xmm9
    addsd   %xmm0, %xmm9
    mulsd   %xmm8, %xmm8
    mulsd   C_1312(%rip), %xmm8
    mulsd   %xmm9, %xmm9
    mulsd   C_QUARTER(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, %xmm5

    /* b2 */
    movsd   %xmm1, %xmm8
    subsd   %xmm2, %xmm8
    subsd   %xmm2, %xmm8
    addsd   %xmm3, %xmm8
    movsd   %xmm1, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   %xmm8, %xmm8
    mulsd   C_1312(%rip), %xmm8
    mulsd   %xmm9, %xmm9
    mulsd   C_QUARTER(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, %xmm6

    /* b3 */
    movsd   %xmm2, %xmm8
    subsd   %xmm3, %xmm8
    subsd   %xmm3, %xmm8
    addsd   %xmm4, %xmm8
    movsd   %xmm2, %xmm9
    mulsd   C_THREE(%rip), %xmm9
    movsd   %xmm3, %xmm10
    mulsd   C_FOUR(%rip), %xmm10
    subsd   %xmm10, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm8, %xmm8
    mulsd   C_1312(%rip), %xmm8
    mulsd   %xmm9, %xmm9
    mulsd   C_QUARTER(%rip), %xmm9
    addsd   %xmm9, %xmm8
    movsd   %xmm8, %xmm7

    /* tau = |b1-b3| */
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   C_ABSMASK(%rip), %xmm8

    /* c1,c2,c3 */
    movsd   %xmm8, %xmm9
    movsd   %xmm5, %xmm10
    addsd   C_EPS(%rip), %xmm10
    divsd   %xmm10, %xmm9
    addsd   C_ONE(%rip), %xmm9
    movsd   %xmm9, %xmm5

    movsd   %xmm8, %xmm9
    movsd   %xmm6, %xmm10
    addsd   C_EPS(%rip), %xmm10
    divsd   %xmm10, %xmm9
    addsd   C_ONE(%rip), %xmm9
    movsd   %xmm9, %xmm6

    movsd   %xmm8, %xmm9
    movsd   %xmm7, %xmm10
    addsd   C_EPS(%rip), %xmm10
    divsd   %xmm10, %xmm9
    addsd   C_ONE(%rip), %xmm9
    movsd   %xmm9, %xmm7

    /* r1,r2,r3 (right-face candidates) */
    movsd   %xmm0, %xmm8
    mulsd   C_TWO(%rip), %xmm8
    movsd   %xmm1, %xmm10
    mulsd   C_SEVEN(%rip), %xmm10
    subsd   %xmm10, %xmm8
    movsd   %xmm2, %xmm10
    mulsd   C_ELEVEN(%rip), %xmm10
    addsd   %xmm10, %xmm8
    mulsd   C_SIXTH(%rip), %xmm8

    movsd   %xmm2, %xmm9
    mulsd   C_FIVE(%rip), %xmm9
    movsd   %xmm3, %xmm10
    mulsd   C_TWO(%rip), %xmm10
    addsd   %xmm10, %xmm9
    subsd   %xmm1, %xmm9
    mulsd   C_SIXTH(%rip), %xmm9

    movsd   %xmm2, %xmm10
    mulsd   C_TWO(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   C_FIVE(%rip), %xmm11
    addsd   %xmm11, %xmm10
    subsd   %xmm4, %xmm10
    mulsd   C_SIXTH(%rip), %xmm10

    /* weighted right sum */
    movsd   %xmm5, %xmm11
    mulsd   C_PT1(%rip), %xmm11
    movsd   %xmm6, %xmm12
    mulsd   C_PT6(%rip), %xmm12
    movsd   %xmm7, %xmm13
    mulsd   C_PT3(%rip), %xmm13

    movsd   %xmm11, %xmm14
    addsd   %xmm12, %xmm14
    addsd   %xmm13, %xmm14

    mulsd   %xmm8, %xmm11
    mulsd   %xmm9, %xmm12
    mulsd   %xmm10, %xmm13
    addsd   %xmm12, %xmm11
    addsd   %xmm13, %xmm11
    divsd   %xmm14, %xmm11

    /* left candidates l1,l2,l3 */
    movsd   %xmm1, %xmm8
    mulsd   C_FIVE(%rip), %xmm8
    movsd   %xmm2, %xmm12
    mulsd   C_TWO(%rip), %xmm12
    addsd   %xmm12, %xmm8
    subsd   %xmm0, %xmm8
    mulsd   C_SIXTH(%rip), %xmm8

    movsd   %xmm1, %xmm9
    mulsd   C_TWO(%rip), %xmm9
    movsd   %xmm2, %xmm12
    mulsd   C_FIVE(%rip), %xmm12
    addsd   %xmm12, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   C_SIXTH(%rip), %xmm9

    movsd   %xmm2, %xmm10
    mulsd   C_ELEVEN(%rip), %xmm10
    movsd   %xmm3, %xmm12
    mulsd   C_SEVEN(%rip), %xmm12
    subsd   %xmm12, %xmm10
    movsd   %xmm4, %xmm12
    mulsd   C_TWO(%rip), %xmm12
    addsd   %xmm12, %xmm10
    mulsd   C_SIXTH(%rip), %xmm10

    /* weighted left sum */
    movsd   %xmm5, %xmm12
    mulsd   C_PT3(%rip), %xmm12
    movsd   %xmm6, %xmm13
    mulsd   C_PT6(%rip), %xmm13
    movsd   %xmm7, %xmm14
    mulsd   C_PT1(%rip), %xmm14

    movsd   %xmm12, %xmm15
    addsd   %xmm13, %xmm15
    addsd   %xmm14, %xmm15

    mulsd   %xmm8, %xmm12
    mulsd   %xmm9, %xmm13
    mulsd   %xmm10, %xmm14
    addsd   %xmm13, %xmm12
    addsd   %xmm14, %xmm12
    divsd   %xmm15, %xmm12

    /* mix with flat[i] */
    movsd   (%r11), %xmm13
    movsd   C_ONE(%rip), %xmm14
    subsd   %xmm13, %xmm14

    mulsd   %xmm13, %xmm11
    movsd   %xmm2, %xmm10
    mulsd   %xmm14, %xmm10
    addsd   %xmm10, %xmm11

    mulsd   %xmm13, %xmm12
    movsd   %xmm2, %xmm9
    mulsd   %xmm14, %xmm9
    addsd   %xmm9, %xmm12

    /* clamp to s2 if (right-s2)*(s2-left) <= 0 */
    movsd   %xmm11, %xmm8
    subsd   %xmm2, %xmm8
    movsd   %xmm2, %xmm9
    subsd   %xmm12, %xmm9
    mulsd   %xmm9, %xmm8

    pxor    %xmm10, %xmm10
    ucomisd %xmm10, %xmm8
    ja      77f
    movsd   %xmm2, %xmm11
    movsd   %xmm2, %xmm12
77:

    movsd   %xmm12, \off(%r12)
    movsd   %xmm11, \off(%r13)
.endm

    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    push    %r12
    push    %r13
    sub     $16, %rsp
    movsd   %xmm0, (%rsp)      /* smalldens */
    movsd   %xmm1, 8(%rsp)     /* smallpres */

    mov     %rsi, %r10         /* row pointer into q (s0 base) */
    mov     %rdx, %r11         /* flat pointer */
    mov     %rcx, %r12         /* qm pointer */
    mov     %r8, %r13          /* qp pointer */

.Lloop:
    DOVAR 0
    DOVAR 8
    DOVAR 16
    DOVAR 24
    DOVAR 32
    DOVAR 40
    DOVAR 48

    /* clamp density (offset 0) */
    movsd   (%r12), %xmm0
    maxsd   (%rsp), %xmm0
    movsd   %xmm0, (%r12)
    movsd   (%r13), %xmm0
    maxsd   (%rsp), %xmm0
    movsd   %xmm0, (%r13)

    /* clamp pressure (offset 32) */
    movsd   32(%r12), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 32(%r12)
    movsd   32(%r13), %xmm0
    maxsd   8(%rsp), %xmm0
    movsd   %xmm0, 32(%r13)

    add     $56, %r10
    add     $8, %r11
    add     $56, %r12
    add     $56, %r13
    dec     %rdi
    jnz     .Lloop

    add     $16, %rsp
    pop     %r13
    pop     %r12
    ret
    .size spark_weno, .-spark_weno
