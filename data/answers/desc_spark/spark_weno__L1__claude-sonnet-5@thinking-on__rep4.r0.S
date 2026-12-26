/* x86-64 AT&T-syntax implementation of spark_weno
 * SysV calling convention:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 */

    .section .rodata
    .align 16
.LC_ABSMASK:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .align 8
.LC_TWO:
    .double 2.0
.LC_THREE:
    .double 3.0
.LC_FOUR:
    .double 4.0
.LC_FIVE:
    .double 5.0
.LC_SEVEN:
    .double 7.0
.LC_ELEVEN:
    .double 11.0
.LC_1312:
    .double 1.083333333333333333
.LC_14:
    .double 0.25
.LC_EPS:
    .double 1e-36
.LC_ONE:
    .double 1.0
.LC_D1R:
    .double 0.1
.LC_D2R:
    .double 0.6
.LC_D3R:
    .double 0.3
.LC_D1L:
    .double 0.3
.LC_D2L:
    .double 0.6
.LC_D3L:
    .double 0.1
.LC_SIXTH:
    .double 0.166666666666666666
.LC_ZERO:
    .double 0.0

    .section .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    movapd  %xmm0, %xmm14          /* smalldens kept for whole function */
    movapd  %xmm1, %xmm15          /* smallpres kept for whole function */

    test    %rdi, %rdi
    jle     .Ldone

.Louter:
    xor     %r9d, %r9d
.Lvloop:
    movsd   (%rsi,%r9), %xmm0          /* s0 */
    movsd   56(%rsi,%r9), %xmm1        /* s1 */
    movsd   112(%rsi,%r9), %xmm2       /* s2 */
    movsd   168(%rsi,%r9), %xmm3       /* s3 */
    movsd   224(%rsi,%r9), %xmm4       /* s4 */

    /* b1 */
    movsd   %xmm1, %xmm12
    mulsd   .LC_TWO(%rip), %xmm12
    movsd   %xmm0, %xmm13
    subsd   %xmm12, %xmm13
    addsd   %xmm2, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .LC_1312(%rip), %xmm13
    movsd   %xmm13, %xmm5

    movsd   %xmm1, %xmm12
    mulsd   .LC_FOUR(%rip), %xmm12
    movsd   %xmm2, %xmm13
    mulsd   .LC_THREE(%rip), %xmm13
    movsd   %xmm0, %xmm9
    subsd   %xmm12, %xmm9
    addsd   %xmm13, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .LC_14(%rip), %xmm9
    addsd   %xmm9, %xmm5

    /* b2 */
    movsd   %xmm2, %xmm12
    mulsd   .LC_TWO(%rip), %xmm12
    movsd   %xmm1, %xmm13
    subsd   %xmm12, %xmm13
    addsd   %xmm3, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .LC_1312(%rip), %xmm13
    movsd   %xmm13, %xmm6

    movsd   %xmm1, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .LC_14(%rip), %xmm9
    addsd   %xmm9, %xmm6

    /* b3 */
    movsd   %xmm3, %xmm12
    mulsd   .LC_TWO(%rip), %xmm12
    movsd   %xmm2, %xmm13
    subsd   %xmm12, %xmm13
    addsd   %xmm4, %xmm13
    mulsd   %xmm13, %xmm13
    mulsd   .LC_1312(%rip), %xmm13
    movsd   %xmm13, %xmm7

    movsd   %xmm2, %xmm12
    mulsd   .LC_THREE(%rip), %xmm12
    movsd   %xmm3, %xmm13
    mulsd   .LC_FOUR(%rip), %xmm13
    movsd   %xmm12, %xmm9
    subsd   %xmm13, %xmm9
    addsd   %xmm4, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .LC_14(%rip), %xmm9
    addsd   %xmm9, %xmm7

    /* tau = |b1 - b3| */
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .LC_ABSMASK(%rip), %xmm8

    /* c1,c2,c3 = 1 + tau/(bk+eps) */
    movsd   %xmm5, %xmm12
    addsd   .LC_EPS(%rip), %xmm12
    movsd   %xmm8, %xmm9
    divsd   %xmm12, %xmm9
    addsd   .LC_ONE(%rip), %xmm9

    movsd   %xmm6, %xmm12
    addsd   .LC_EPS(%rip), %xmm12
    movsd   %xmm8, %xmm10
    divsd   %xmm12, %xmm10
    addsd   .LC_ONE(%rip), %xmm10

    movsd   %xmm7, %xmm12
    addsd   .LC_EPS(%rip), %xmm12
    movsd   %xmm8, %xmm11
    divsd   %xmm12, %xmm11
    addsd   .LC_ONE(%rip), %xmm11

    /* right-side weights */
    movsd   %xmm9, %xmm5
    mulsd   .LC_D1R(%rip), %xmm5
    movsd   %xmm10, %xmm6
    mulsd   .LC_D2R(%rip), %xmm6
    movsd   %xmm11, %xmm7
    mulsd   .LC_D3R(%rip), %xmm7

    movsd   %xmm5, %xmm12
    addsd   %xmm6, %xmm12
    addsd   %xmm7, %xmm12

    divsd   %xmm12, %xmm5
    divsd   %xmm12, %xmm6
    divsd   %xmm12, %xmm7

    /* poly1r = 2*s0 - 7*s1 + 11*s2 */
    movsd   %xmm0, %xmm13
    mulsd   .LC_TWO(%rip), %xmm13
    movsd   %xmm1, %xmm8
    mulsd   .LC_SEVEN(%rip), %xmm8
    subsd   %xmm8, %xmm13
    movsd   %xmm2, %xmm8
    mulsd   .LC_ELEVEN(%rip), %xmm8
    addsd   %xmm8, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    mulsd   %xmm5, %xmm13
    movsd   %xmm13, %xmm12

    /* poly2r = -s1 + 5*s2 + 2*s3 */
    movsd   %xmm2, %xmm13
    mulsd   .LC_FIVE(%rip), %xmm13
    movsd   %xmm3, %xmm8
    mulsd   .LC_TWO(%rip), %xmm8
    addsd   %xmm8, %xmm13
    subsd   %xmm1, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm13, %xmm12

    /* poly3r = 2*s2 + 5*s3 - s4 */
    movsd   %xmm2, %xmm13
    mulsd   .LC_TWO(%rip), %xmm13
    movsd   %xmm3, %xmm8
    mulsd   .LC_FIVE(%rip), %xmm8
    addsd   %xmm8, %xmm13
    subsd   %xmm4, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm12
    /* xmm12 = r (right face value, before blend) */

    /* left-side weights */
    movsd   %xmm9, %xmm5
    mulsd   .LC_D1L(%rip), %xmm5
    movsd   %xmm10, %xmm6
    mulsd   .LC_D2L(%rip), %xmm6
    movsd   %xmm11, %xmm7
    mulsd   .LC_D3L(%rip), %xmm7

    movsd   %xmm5, %xmm13
    addsd   %xmm6, %xmm13
    addsd   %xmm7, %xmm13

    divsd   %xmm13, %xmm5
    divsd   %xmm13, %xmm6
    divsd   %xmm13, %xmm7

    /* poly1l = -s0 + 5*s1 + 2*s2 */
    movsd   %xmm1, %xmm13
    mulsd   .LC_FIVE(%rip), %xmm13
    movsd   %xmm2, %xmm8
    mulsd   .LC_TWO(%rip), %xmm8
    addsd   %xmm8, %xmm13
    subsd   %xmm0, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    mulsd   %xmm5, %xmm13
    movsd   %xmm13, %xmm9

    /* poly2l = 2*s1 + 5*s2 - s3 */
    movsd   %xmm1, %xmm13
    mulsd   .LC_TWO(%rip), %xmm13
    movsd   %xmm2, %xmm8
    mulsd   .LC_FIVE(%rip), %xmm8
    addsd   %xmm8, %xmm13
    subsd   %xmm3, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm13, %xmm9

    /* poly3l = 11*s2 - 7*s3 + 2*s4 */
    movsd   %xmm2, %xmm13
    mulsd   .LC_ELEVEN(%rip), %xmm13
    movsd   %xmm3, %xmm8
    mulsd   .LC_SEVEN(%rip), %xmm8
    subsd   %xmm8, %xmm13
    movsd   %xmm4, %xmm8
    mulsd   .LC_TWO(%rip), %xmm8
    addsd   %xmm8, %xmm13
    mulsd   .LC_SIXTH(%rip), %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm9
    /* xmm9 = l (left face value, before blend) */

    /* blend with flatness f */
    movsd   (%rdx), %xmm10

    movsd   %xmm12, %xmm13
    subsd   %xmm2, %xmm13
    mulsd   %xmm10, %xmm13
    addsd   %xmm2, %xmm13
    movsd   %xmm13, %xmm12

    movsd   %xmm9, %xmm13
    subsd   %xmm2, %xmm13
    mulsd   %xmm10, %xmm13
    addsd   %xmm2, %xmm13
    movsd   %xmm13, %xmm9

    /* monotonicity check: (r-s2)*(s2-l) <= 0 -> flatten */
    movsd   %xmm12, %xmm13
    subsd   %xmm2, %xmm13
    movsd   %xmm2, %xmm8
    subsd   %xmm9, %xmm8
    mulsd   %xmm8, %xmm13
    comisd  .LC_ZERO(%rip), %xmm13
    jbe     1f
    jmp     2f
1:
    movsd   %xmm2, %xmm12
    movsd   %xmm2, %xmm9
2:
    movsd   %xmm12, (%r8,%r9)
    movsd   %xmm9, (%rcx,%r9)

    add     $8, %r9
    cmp     $56, %r9
    jl      .Lvloop

    /* clamp density (v=0, offset 0) and pressure (v=4, offset 32) */
    movsd   (%rcx), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%rcx)
    movsd   (%r8), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, (%r8)

    movsd   32(%rcx), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%rcx)
    movsd   32(%r8), %xmm0
    maxsd   %xmm15, %xmm0
    movsd   %xmm0, 32(%r8)

    add     $56, %rsi
    add     $8, %rdx
    add     $56, %rcx
    add     $56, %r8
    dec     %rdi
    jnz     .Louter

.Ldone:
    ret
    .size spark_weno, .-spark_weno
