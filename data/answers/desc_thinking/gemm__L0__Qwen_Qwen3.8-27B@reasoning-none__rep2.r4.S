    .text
    .globl gemm
    .type gemm, @function

    # gemm(ni, nj, nk, alpha, beta, C, A, B)
    # %rdi=ni, %rsi=nj, %rdx=nk, %xmm0=alpha, %xmm1=beta, %rcx=C, %r8=A, %r9=B

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp

    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movapd  %xmm0, %xmm6    # alpha
    movapd  %xmm1, %xmm7    # beta

    xorl    %eax, %eax      # i = 0
.Lloop_i:
    cmpq    %r12, %rax
    jge     .Ldone_i

    # C_i = C + i*nj
    movq    %rax, %rdx
    imulq   %r13, %rdx
    leaq    (%rcx,%rdx,8), %r15    # r15 = &C[i*nj]

    # Multiply C row by beta
    xorl    %r10d, %r10d  # j = 0
.Lmul_beta:
    cmpq    %r13, %r10
    jge     .Lmul_beta_done
    movsd   (%r15,%r10,8), %xmm0
    mulsd   %xmm7, %xmm0
    movsd   %xmm0, (%r15,%r10,8)
    incq    %r10
    jmp     .Lmul_beta
.Lmul_beta_done:

    # k loop
    xorl    %edx, %edx    # k = 0
.Lloop_k:
    cmpq    %r14, %rdx
    jge     .Ldone_k

    # a_val = A[i*nk + k]
    movq    %rax, %rbx
    imulq   %r14, %rbx
    addq    %rdx, %rbx
    movsd   (%r8,%rbx,8), %xmm2   # A[i*nk+k]
    mulsd   %xmm6, %xmm2           # alpha * A_val

    # B_row = B + k*nj
    movq    %rdx, %rbx
    imulq   %r13, %rbx
    leaq    (%r9,%rbx,8), %r11    # r11 = &B[k*nj]

    # j loop
    xorl    %r10d, %r10d  # j = 0
.Lloop_j:
    cmpq    %r13, %r10
    jge     .Ldone_j
    # C[i*nj+j] += alpha*A_val * B[k*nj+j]
    movsd   (%r11,%r10,8), %xmm0   # B[k*nj+j]
    mulsd   %xmm2, %xmm0            # alpha*A_val * B_val
    movsd   (%r15,%r10,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15,%r10,8)
    incq    %r10
    jmp     .Lloop_j
.Ldone_j:

    incq    %rdx
    jmp     .Lloop_k
.Ldone_k:

    incq    %rax
    jmp     .Lloop_i
.Ldone_i:

    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

    .size gemm, . - gemm
    .section .note.GNU-stack,"",@progbits
