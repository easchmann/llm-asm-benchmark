.text
.globl spark_flattening
.type spark_flattening,@function

.macro COMPUTE_F dst, jreg
    movq    \jreg, %rax
    addq    $3, %rax
    imulq   $7, %rax, %rax
    leaq    (%rsi,%rax,8), %rcx

    /* p_j */
    movsd   32(%rcx), %xmm0

    /* p_{j+1}, p_{j-1} */
    movsd   56+32(%rcx), %xmm1
    movsd   -56+32(%rcx), %xmm2

    /* Delta p_j = |p_{j+1} - p_{j-1}| */
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    andpd   PD_ABS_MASK(%rip), %xmm3

    /* p_{j+2}, p_{j-2} */
    movsd   112+32(%rcx), %xmm4
    movsd   -112+32(%rcx), %xmm5

    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6
    andpd   PD_ABS_MASK(%rip), %xmm6

    movsd   ETA(%rip), %xmm7
    maxsd   %xmm7, %xmm6

    /* b_j = Delta p_j / max(eta, |...|) */
    movsd   %xmm3, %xmm8
    divsd   %xmm6, %xmm8

    /* gamma_j * p_j */
    movsd   40(%rcx), %xmm9
    mulsd   %xmm0, %xmm9

    /* Z_j = Delta p_j / (gamma_j p_j) */
    movsd   %xmm3, %xmm10
    divsd   %xmm9, %xmm10

    /* a_j = max(0, min(1, (0.85 - b_j)*10)) */
    movsd   C085(%rip), %xmm11
    subsd   %xmm8, %xmm11
    mulsd   C_INV010(%rip), %xmm11
    xorpd   %xmm12, %xmm12
    maxsd   %xmm12, %xmm11
    movsd   C1(%rip), %xmm12
    minsd   %xmm12, %xmm11
    /* xmm11 now holds a_j */

    /* u_{j+1}, u_{j-1} */
    movsd   56+8(%rcx), %xmm13
    movsd   -56+8(%rcx), %xmm14

    /* compare: if u_{j+1} < u_{j-1} then compute f, else f = 1 */
    comisd  %xmm14, %xmm13
    jae     3f
    movsd   C075(%rip), %xmm15
    subsd   %xmm10, %xmm15
    mulsd   C_INV050(%rip), %xmm15
    xorpd   %xmm0, %xmm0
    maxsd   %xmm0, %xmm15
    movsd   C1(%rip), %xmm0
    minsd   %xmm0, %xmm15
    /* xmm15 = min(1, (0.75-Z)*2) ; now clamp with max(0,...) already via max(a_j,...) below */
    maxsd   %xmm11, %xmm15
    movsd   %xmm15, \dst
    jmp     4f
3:
    movsd   C1(%rip), \dst
4:
.endm

.section .rodata
.align 16
PD_ABS_MASK:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
.align 8
ETA:
    .double 1e-99
C085:
    .double 0.85
C075:
    .double 0.75
C1:
    .double 1.0
C_INV010:
    .double 10.0
C_INV050:
    .double 2.0

.text
spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %r9, %r9

.Lloop:
    movq    %r9, %r10
    decq    %r10
    COMPUTE_F %xmm1, %r10

    movq    %r9, %r10
    COMPUTE_F %xmm2, %r10

    movq    %r9, %r10
    incq    %r10
    COMPUTE_F %xmm3, %r10

    minsd   %xmm2, %xmm1
    minsd   %xmm3, %xmm1

    movsd   %xmm1, (%rdx,%r9,8)

    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lloop

.Ldone:
    ret

.size spark_flattening, .-spark_flattening
