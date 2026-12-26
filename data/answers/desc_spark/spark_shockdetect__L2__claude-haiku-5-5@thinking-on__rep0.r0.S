/* spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * SysV AMD64: rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * Cell i (-1 <= i <= n) lives at q + 56*(i+1); fields: 0 rho, 8 u, 16 v,
 * 24 w, 32 p, 40 gamma, 48 e. The loop walks a pointer r9 to cell i and
 * uses r9-56 and r9+56 for the neighbours. Only SSE2 scalar instructions
 * are used. No stack, no calls, and only caller-saved registers.
 */

    .section .rodata
    .p2align 4
.Lhalf:
    .double 0.5
.Lneg01:
    .double -0.1
    .p2align 4
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

/* SOUND ptr, dst, tmp
 *   dst = sqrt(gamma * p / max(rho, tau))   (tau in %xmm15)
 */
    .macro SOUND ptr, dst, tmp
    movsd 40(\ptr), \dst
    movsd 32(\ptr), \tmp
    mulsd \tmp, \dst
    movsd 0(\ptr), \tmp
    maxsd %xmm15, \tmp
    divsd \tmp, \dst
    sqrtsd \dst, \dst
    .endm

spark_shockdetect:
    testq %rdi, %rdi
    jle .Ldone

    movapd %xmm0, %xmm15          /* tau */
    xorl   %r8d, %r8d             /* i = 0 */
    leaq   56(%rsi), %r9          /* r9 -> cell i (cell 0) */
    movq   %rdx, %r10             /* r10 -> shock[i] */

.Lloop:
    leaq -56(%r9), %rax           /* cell i-1 */
    leaq  56(%r9), %rcx           /* cell i+1 */

    /* p_min -> xmm4 */
    movsd 32(%rax), %xmm1
    movsd 32(%r9),  %xmm2
    movsd 32(%rcx), %xmm3
    movapd %xmm1, %xmm4
    minsd  %xmm2, %xmm4
    minsd  %xmm3, %xmm4

    /* c_{i-1} -> xmm5, c_i -> xmm6, c_{i+1} -> xmm7 */
    SOUND %rax, %xmm5, %xmm8
    SOUND %r9,  %xmm6, %xmm8
    SOUND %rcx, %xmm7, %xmm8

    /* c_min -> xmm9 */
    movapd %xmm5, %xmm9
    minsd  %xmm6, %xmm9
    minsd  %xmm7, %xmm9

    /* G = |0.5*(p_{i+1} - p_{i-1})| -> xmm10 */
    movsd 32(%rcx), %xmm10
    subsd 32(%rax), %xmm10
    mulsd .Lhalf(%rip), %xmm10
    andpd .Labsmask(%rip), %xmm10

    /* 0.5*p_min -> xmm4 */
    mulsd .Lhalf(%rip), %xmm4

    /* D = 0.5*(u_{i+1} - u_{i-1}) -> xmm12 */
    movsd 8(%rcx), %xmm12
    subsd 8(%rax), %xmm12
    mulsd .Lhalf(%rip), %xmm12

    /* -0.1*c_min -> xmm9 */
    mulsd .Lneg01(%rip), %xmm9

    movq $0, (%r10)
    /* need G >= 0.5*p_min  (xmm10 >= xmm4) */
    ucomisd %xmm4, %xmm10
    jb .Lnext
    /* need D <= -0.1*c_min (xmm9 >= xmm12) */
    ucomisd %xmm12, %xmm9
    jb .Lnext
    movq $1, (%r10)

.Lnext:
    addq $8, %r10
    addq $56, %r9
    incq %r8
    cmpq %rdi, %r8
    jl .Lloop

.Ldone:
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .note.GNU-stack,"",@progbits
