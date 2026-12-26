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

    # Map arguments
    movq    %rdi, %r10           # n
    movq    %rsi, %r12           # x1
    movq    %rdx, %r13           # x2
    movq    %rcx, %r14           # y_1
    movq    %r8,  %r15           # y_2
    movq    %r9,  %rbx           # A

    # ------------- x1[i] += sum_j A[i][j] * y_1[j] -------------
    xorq    %r8, %r8             # i = 0
    movq    %rbx, %rsi           # ptr to row i of A

L_x1_outer:
    cmpq    %r10, %r8
    jge     L_x1_done

    vpxor   %ymm2, %ymm2, %ymm2
    xorq    %rdx, %rdx           # j = 0

    # Fall back to scalar for small n
    cmpq    $4, %r10
    jl      L_x1_scalar

L_x1_vec:
    movq    %r10, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      L_x1_tail
    vmovupd (%rsi, %rdx, 8), %ymm3
    vmovupd (%r14, %rdx, 8), %ymm1
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rdx
    jmp     L_x1_vec

L_x1_tail:
    cmpq    %r10, %rdx
    jge     L_x1_reduce
    vmovsd  (%rsi, %rdx, 8), %xmm0
    vmulsd  (%r14, %rdx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %rdx
    jmp     L_x1_tail

L_x1_scalar:
    cmpq    %r10, %rdx
    jge     L_x1_reduce
    vmovsd  (%rsi, %rdx, 8), %xmm0
    vmulsd  (%r14, %rdx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %rdx
    jmp     L_x1_scalar

L_x1_reduce:
    # Reduce ymm2 -> scalar sum in xmm1[0]
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2       # xmm2 = [a0+a2, a1+a3]
    vhaddpd %xmm2, %xmm2, %xmm1       # xmm1[0] = (a0+a2)+(a1+a3)
    vaddsd  (%r12, %r8, 8), %xmm1, %xmm0
    vmovsd  %xmm0, (%r12, %r8, 8)

    addq    %r10, %rsi
    incq    %r8
    jmp     L_x1_outer

L_x1_done:

    # ------------- x2[i] += sum_j A[j][i] * y_2[j] -------------
    xorq    %r8, %r8             # i = 0
    movq    %rbx, %rsi           # ptr to A[0][i] (column i)

L_x2_outer:
    cmpq    %r10, %r8
    jge     L_x2_done

    vpxor   %ymm2, %ymm2, %ymm2
    xorq    %rdx, %rdx           # j = 0
    movq    %rsi, %rcx           # ptr to A[j][i]

    cmpq    $4, %r10
    jl      L_x2_scalar

L_x2_vec:
    movq    %r10, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      L_x2_tail
    # Gather A[j..j+3][i] into ymm3
    vmovsd  (%rcx), %xmm3                   # A[j][i]
    leaq    (%rcx, %r10, 8), %rdi           # ptr to A[j+1][i]
    vmovhpd (%rdi), %xmm3, %xmm3            # A[j+1][i]
    leaq    (%rdi, %r10, 8), %rdi           # ptr to A[j+2][i]
    vmovsd  (%rdi), %xmm4                   # A[j+2][i]
    leaq    (%rdi, %r10, 8), %rdi           # ptr to A[j+3][i]
    vmovhpd (%rdi), %xmm4, %xmm4            # A[j+3][i]
    vinsertf128 $1, %xmm4, %ymm3, %ymm3
    vmovupd (%r15, %rdx, 8), %ymm5
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rdx
    leaq    (%rdi, %r10, 8), %rcx           # ptr to A[j+4][i]
    jmp     L_x2_vec

L_x2_tail:
    cmpq    %r10, %rdx
    jge     L_x2_reduce
    vmovsd  (%rcx), %xmm0
    vmulsd  (%r15, %rdx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    leaq    (%rcx, %r10, 8), %rcx
    incq    %rdx
    jmp     L_x2_tail

L_x2_scalar:
    cmpq    %r10, %rdx
    jge     L_x2_reduce
    vmovsd  (%rcx), %xmm0
    vmulsd  (%r15, %rdx, 8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    leaq    (%rcx, %r10, 8), %rcx
    incq    %rdx
    jmp     L_x2_scalar

L_x2_reduce:
    # Reduce ymm2 -> scalar sum in xmm1[0]
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm1
    vaddsd  (%r13, %r8, 8), %xmm1, %xmm0
    vmovsd  %xmm0, (%r13, %r8, 8)

    addq    $8, %rsi
    incq    %r8
    jmp     L_x2_outer

L_x2_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
