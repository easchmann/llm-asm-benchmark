    .text
    .globl mvt
    .type mvt, @function
mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Map arguments to callee-saved registers
    movl    %edi, %r10d         # n
    movq    %rsi, %r12          # x1
    movq    %rdx, %r13          # x2
    movq    %rcx, %r14          # y_1
    movq    %r8,  %r15          # y_2
    movq    %r9,  %rbx          # A

    vzeroupper

    # ------------- x1[i] += sum_j A[i][j] * y_1[j] -------------
    xorl    %r8d, %r8d          # i = 0
    movq    %rbx, %rsi          # pointer to row i of A

L_x1_loop:
    cmpq    %r10, %r8
    jge     L_x1_done

    vpxor   %ymm2, %ymm2, %ymm2
    xorl    %edx, %edx          # j = 0

    cmpq    $3, %r10
    jle     L_x1_scalar

L_x1_vec:
    cmpq    %r10, %rdx
    jge     L_x1_tail
    vmovupd (%rsi, %rdx, 8), %ymm3
    vmovupd (%r14, %rdx, 8), %ymm1
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rdx
    cmpq    %r10, %rdx
    jle     L_x1_vec

L_x1_tail:
    cmpq    %r10, %rdx
    jge     L_x1_reduce
    vmovsd  (%rsi, %rdx, 8), %xmm0
    vmulsd  (%r14, %rdx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %ymm2, %ymm2
    incq    %rdx
    cmpq    %r10, %rdx
    jl      L_x1_tail
    jmp     L_x1_reduce

L_x1_scalar:
    cmpq    %r10, %rdx
    jge     L_x1_reduce
    vmovsd  (%rsi, %rdx, 8), %xmm0
    vmulsd  (%r14, %rdx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %ymm2, %ymm2
    incq    %rdx
    cmpq    %r10, %rdx
    jl      L_x1_scalar

L_x1_reduce:
    # Reduce ymm2 -> scalar in xmm0
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vunpcklpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm0
    vaddsd  (%r12, %r8, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %r8, 8)

    leaq    (%rsi, %r10, 8), %rsi
    incq    %r8
    cmpq    %r10, %r8
    jl      L_x1_loop

L_x1_done:

    # ------------- x2[i] += sum_j A[j][i] * y_2[j] -------------
    xorl    %r8d, %r8d          # i = 0
    movq    %rbx, %rsi          # pointer to column 0 of A (A[0][0])

L_x2_outer:
    cmpq    %r10, %r8
    jge     L_x2_done

    vpxor   %ymm2, %ymm2, %ymm2
    xorl    %edx, %edx          # j = 0
    movq    %rsi, %rcx          # pointer to A[j][i]

    cmpq    $3, %r10
    jle     L_x2_scalar

L_x2_vecloop:
    cmpq    %r10, %rdx
    jge     L_x1_tail2          # unused label trick (see below)
    # Load 4 consecutive elements of column i at rows j..j+3 into vector
    vmovsd  (%rcx), %xmm3
    leaq    (%rcx, %r10, 8), %rdi
    vmovhpd (%rdi), %xmm3, %xmm3
    leaq    (%rdi, %r10, 8), %rdi
    vmovsd  (%rdi), %xmm4
    leaq    (%rdi, %r10, 8), %rdi
    vmovhpd (%rdi), %xmm4, %xmm4
    vinsertf128 $1, %xmm4, %ymm3, %ymm3
    # Load y_2[j..j+3]
    vmovupd (%r15, %rdx, 8), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rdx
    leaq    (%rdi, %r10, 8), %rcx
    cmpq    %r10, %rdx
    jl      L_x2_vecloop

L_x1_tail2:
L_x2_tail:
    cmpq    %r10, %rdx
    jge     L_x2_reduce
    vmovsd  (%rcx), %xmm0
    vmulsd  (%r15, %rdx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %ymm2, %ymm2
    addq    %r10, %rcx
    incq    %rdx
    cmpq    %r10, %rdx
    jl      L_x2_tail
    jmp     L_x2_reduce

L_x2_scalar:
    cmpq    %r10, %rdx
    jge     L_x2_reduce
    vmovsd  (%rcx), %xmm0
    vmulsd  (%r15, %rdx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %ymm2, %ymm2
    addq    %r10, %rcx
    incq    %rdx
    cmpq    %r10, %rdx
    jl      L_x2_scalar

L_x2_reduce:
    # Reduce ymm2 -> scalar in xmm0
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vunpcklpd %xmm2, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm0
    vaddsd  (%r13, %r8, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %r8, 8)

    addq    $8, %rsi
    incq    %r8
    cmpq    %r10, %r8
    jl      L_x2_outer

L_x2_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

