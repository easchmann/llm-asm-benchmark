    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14

    cmpq    $0, %r12
    jle     .Lret

    xorq    %r15, %r15

.Lloop:
    leaq    0(,%r15,7), %rax
    addq    %r13, %rax

    movsd   25*8(%rax), %xmm6
    movsd   11*8(%rax), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm6, -16(%rbp)

    movsd   32*8(%rax), %xmm7
    movsd   4*8(%rax), %xmm3
    subsd   %xmm3, %xmm7
    movsd   %xmm7, -24(%rbp)

    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm6
    jae     .Ldp_nonneg
    movsd   .Lneg_one(%rip), %xmm3
    mulsd   %xmm3, %xmm6
.Ldp_nonneg:

    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm7
    jae     .Ldp2_nonneg
    movsd   .Lneg_one(%rip), %xmm3
    mulsd   %xmm3, %xmm7
.Ldp2_nonneg:

    movsd   .Lone_e_99(%rip), %xmm3
    ucomisd %xmm3, %xmm7
    jae     .Ldp2_big
    movsd   %xmm3, %xmm7
.Ldp2_big:

    divsd   %xmm7, %xmm6

    movsd   -16(%rbp), %xmm0
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jae     .Ldp0_nonneg
    movsd   .Lneg_one(%rip), %xmm3
    mulsd   %xmm3, %xmm0
.Ldp0_nonneg:

    movsd   19*8(%rax), %xmm7
    movsd   18*8(%rax), %xmm3
    mulsd   %xmm3, %xmm7
    divsd   %xmm7, %xmm0
    movsd   %xmm0, -32(%rbp)

    movsd   .Lconst_085(%rip), %xmm7
    subsd   %xmm6, %xmm7
    movsd   .Lconst_010(%rip), %xmm3
    divsd   %xmm3, %xmm7

    movsd   .Lconst_10(%rip), %xmm3
    ucomisd %xmm3, %xmm7
    jae     .La_le_1
    movsd   %xmm3, %xmm7
.La_le_1:

    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm7
    jae     .La_nonneg
    movsd   %xmm3, %xmm7
.La_nonneg:

    movsd   %xmm7, -40(%rbp)

    movsd   .Lconst_10(%rip), %xmm0

    movsd   22*8(%rax), %xmm1
    movsd   15*8(%rax), %xmm2
    ucomisd %xmm2, %xmm1
    jae     .Lvelx_done

    movsd   -32(%rbp), %xmm7
    movsd   .Lconst_075(%rip), %xmm3
    subsd   %xmm7, %xmm3
    movsd   .Lconst_050(%rip), %xmm7
    divsd   %xmm7, %xmm3

    movsd   .Lconst_10(%rip), %xmm7
    ucomisd %xmm7, %xmm3
    jae     .Lfz_le_1
    movsd   %xmm7, %xmm3
.Lfz_le_1:

    movsd   -40(%rbp), %xmm7
    ucomisd %xmm7, %xmm3
    jae     .Lfz_ge_a
    movsd   %xmm7, %xmm3
.Lfz_ge_a:

    movsd   %xmm3, %xmm0

.Lvelx_done:
    movsd   .Lconst_10(%rip), %xmm3
    ucomisd %xmm3, %xmm0
    jae     .Lf_le_1
    movsd   %xmm3, %xmm0
.Lf_le_1:

    movsd   %xmm0, 0(%r14,%r15,8)

    incq    %r15
    cmpq    %r12, %r15
    jl      .Lloop

.Lret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .data
    .align 8
.Lone_e_99:
    .value 1e-99
.Lconst_085:
    .value 0.85
.Lconst_010:
    .value 0.10
.Lconst_10:
    .value 1.0
.Lconst_075:
    .value 0.75
.Lconst_050:
    .value 0.50
.Lneg_one:
    .value -1.0
