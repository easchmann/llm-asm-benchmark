.text
.globl spark_shockdetect
.type spark_shockdetect, @function

spark_shockdetect:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbp
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movsd   %xmm0, -8(%rsp)

    cmpq    $0, %r12
    jle     .Ldone

    movq    $0x3FE0000000000000, -16(%rsp)
    movq    $0x3FB999999999999A, -24(%rsp)

    xorq    %r15, %r15

.Lloop:
    movq    %r13, %rbx
    movq    %r15, %rcx
    imulq   $56, %rcx
    addq    %rbx, %rcx
    movq    %rcx, %r8

    leaq    1(%r15), %rcx
    imulq   $56, %rcx
    addq    %rbx, %rcx
    movq    %rcx, %r9

    leaq    2(%r15), %rcx
    imulq   $56, %rcx
    addq    %rbx, %rcx
    movq    %rcx, %r10

    movsd   0(%r8), %xmm0
    movsd   8(%r8), %xmm1
    movsd   32(%r8), %xmm2
    movsd   40(%r8), %xmm3

    movsd   0(%r9), %xmm4
    movsd   8(%r9), %xmm5
    movsd   32(%r9), %xmm6
    movsd   40(%r9), %xmm7

    movsd   0(%r10), %xmm8
    movsd   8(%r10), %xmm9
    movsd   32(%r10), %xmm10
    movsd   40(%r10), %xmm11

    movsd   -8(%rsp), %xmm12

    maxsd   %xmm12, %xmm0
    mulsd   %xmm2, %xmm3
    divsd   %xmm0, %xmm3
    sqrtsd  %xmm3, %xmm3

    maxsd   %xmm12, %xmm4
    mulsd   %xmm6, %xmm7
    divsd   %xmm4, %xmm7
    sqrtsd  %xmm7, %xmm7

    maxsd   %xmm12, %xmm8
    mulsd   %xmm10, %xmm11
    divsd   %xmm8, %xmm11
    sqrtsd  %xmm11, %xmm11

    minsd   %xmm6, %xmm2
    minsd   %xmm10, %xmm2

    minsd   %xmm7, %xmm3
    minsd   %xmm11, %xmm3

    # Save p_min and c_min to stack
    movsd   %xmm2, -32(%rsp)    # p_min
    movsd   %xmm3, -40(%rsp)    # c_min

    # D = 0.5*(u_p1-u_m1)
    subsd   %xmm1, %xmm9
    movsd   -16(%rsp), %xmm13
    mulsd   %xmm9, %xmm13
    movsd   %xmm13, -48(%rsp)   # Save D

    # G = |0.5*(p_p1-p_m1)|
    movsd   32(%r8), %xmm14
    movsd   32(%r10), %xmm15
    subsd   %xmm14, %xmm15
    movsd   -16(%rsp), %xmm13
    mulsd   %xmm15, %xmm13
    comisd  %xmm13, %xmm13
    js      .LnegG
    jmp     .LposG
.LnegG:
    negsd   %xmm13, %xmm13
.LposG:
    # xmm13 = G

    # 0.5*p_min
    movsd   -16(%rsp), %xmm14
    movsd   -32(%rsp), %xmm15
    mulsd   %xmm15, %xmm14      # 0.5*p_min

    comisd  %xmm14, %xmm13      # Compare G with 0.5*p_min
    jb      .Lno_shock

    # -0.1*c_min
    movsd   -24(%rsp), %xmm14
    movsd   -40(%rsp), %xmm15
    mulsd   %xmm15, %xmm14
    negsd   %xmm14, %xmm14      # -0.1*c_min

    movsd   -48(%rsp), %xmm13   # D
    comisd  %xmm14, %xmm13      # Compare D with -0.1*c_min
    ja      .Lno_shock          # If D > -0.1*c_min, no shock
    jbe     .Lyes_shock         # If D <= -0.1*c_min, shock

.Lno_shock:
    movq    $0, 8(%r14, %r15, 8)
    jmp     .Linc

.Lyes_shock:
    movq    $1, 8(%r14, %r15, 8)

.Linc:
    incq    %r15
    cmpq    %r12, %r15
    jl      .Lloop

.Ldone:
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %rbp
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret
