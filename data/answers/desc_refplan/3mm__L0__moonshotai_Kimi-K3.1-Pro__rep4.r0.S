    .text

    # Compute X = Y * Z for the matrix described by the three register
    # arguments.  On entry:
    #   r13 = X, r14 = Y, r12 = Z
    #   rows = number of rows of X/Y
    #   inner = shared inner dimension
    #   cols = number of columns of X/Z
    #
    # Loop registers:
    #   rbx = i, rbp = k, rax = j
    #   r13 = current row of X, r14 = current row of Y
    #   r15 = current row of Z, r10 = cols & -4
    .macro GEMM rows, inner, cols
    movq    \cols, %r10
    andq    $-4, %r10
    xorl    %ebx, %ebx

.Lmm3_row\@:
    # Zero the complete output row before accumulating into it.
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    testq   %r10, %r10
    jz      .Lmm3_zero_scalar\@

.Lmm3_zero_vector\@:
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lmm3_zero_vector\@

.Lmm3_zero_scalar\@:
    cmpq    \cols, %rax
    jae     .Lmm3_zero_done\@
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_zero_scalar\@

.Lmm3_zero_done\@:
    xorl    %ebp, %ebp
    movq    %r12, %r15

.Lmm3_k\@:
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax
    testq   %r10, %r10
    jz      .Lmm3_accumulate_scalar\@

.Lmm3_accumulate_vector\@:
    vmovupd (%r13,%rax,8), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lmm3_accumulate_vector\@

.Lmm3_accumulate_scalar\@:
    cmpq    \cols, %rax
    jae     .Lmm3_k_done\@
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm1
    vmovsd  (%r13,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lmm3_accumulate_scalar\@

.Lmm3_k_done\@:
    leaq    (%r15,\cols,8), %r15
    incq    %rbp
    cmpq    \inner, %rbp
    jb      .Lmm3_k\@

    # Advance to the next rows of X and Y.  Z is restarted from r12.
    leaq    (%r13,\cols,8), %r13
    leaq    (%r14,\inner,8), %r14
    incq    %rbx
    cmpq    \rows, %rbx
    jb      .Lmm3_row\@
    .endm

    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack arguments after the six pushes:
    #   56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F
    #   80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G

    # E = A * B: ni rows, inner dimension nk, nj columns.
    movq    %r9, %r13
    movq    56(%rsp), %r14
    movq    64(%rsp), %r12
    GEMM    %rdi, %rdx, %rsi

    # F = C * D: nj rows, inner dimension nm, nl columns.
    movq    72(%rsp), %r13
    movq    80(%rsp), %r14
    movq    88(%rsp), %r12
    GEMM    %rsi, %r8, %rcx

    # G = E * F: ni rows, inner dimension nj, nl columns.
    movq    96(%rsp), %r13
    movq    %r9, %r14
    movq    72(%rsp), %r12
    GEMM    %rdi, %rsi, %rcx

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
