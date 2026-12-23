    .text
    .globl gemm
    .p2align 4

gemm:
    # void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
    #
    # System V calling convention for x86-64:
    #   %rdi = ni
    #   %rsi = nj
    #   %rdx = nk
    #   %xmm0 = alpha
    #   %xmm1 = beta
    #   %rcx = C
    #   %r8 = A
    #   %r9 = B
    #
    # C = alpha * A * B + beta * C
    # A is ni x nk, B is nk x nj, C is ni x nj, all row-major.
    #
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-7
    # Callee-saved: rbp, rsp, r12-r15, xmm8-15

    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Save xmm8-xmm15 if we use them (we'll use xmm8-xmm11)
    subq    $32, %rsp
    movsd   %xmm8,  0(%rsp)
    movsd   %xmm9,  8(%rsp)
    movsd   %xmm10, 16(%rsp)
    movsd   %xmm11, 24(%rsp)

    # Move parameters into callee-saved registers
    # ni -> r12
    movq    %rdi, %r12
    # nj -> r13
    movq    %rsi, %r13
    # nk -> r14
    movq    %rdx, %r14
    # alpha -> xmm8
    movsd   %xmm0, %xmm8
    # beta -> xmm9
    movsd   %xmm1, %xmm9
    # C -> r15
    movq    %rcx, %r15
    # A -> r10 (caller-saved, but we need to save it)
    # B -> r11 (caller-saved, but we need to save it)
    movq    %r8, %r10
    movq    %r9, %r11

    # Loop over i from 0 to ni-1
    xorq    %rax, %rax        # i = 0

    .Lloop_i:
    cmpq    %r12, %rax
    jge     .Lend_i

    # For this i, precompute base offsets
    # A_row_base = A + i * nk * 8
    # C_row_base = C + i * nj * 8
    movq    %rax, %rbx
    imulq   %r14, %rbx        # rbx = i * nk
    leaq    (%r10, %rbx, 8), %r14  # r14 = &A[i][0]
    
    movq    %rax, %rbx
    imulq   %r13, %rbx        # rbx = i * nj
    leaq    (%r15, %rbx, 8), %r15  # r15 = &C[i][0]

    # Loop over j from 0 to nj-1
    xorq    %rbx, %rbx        # j = 0

    .Lloop_j:
    cmpq    %r13, %rbx
    jge     .Lend_j

    # For each (i, j), compute the dot product
    # acc = 0
    xorpd   %xmm10, %xmm10

    # Loop over k from 0 to nk-1
    xorq    %rdx, %rdx        # k = 0

    .Lloop_k:
    cmpq    %r14, %rdx
    jge     .Lend_k

    # Load A[i][k] = *(A + i*nk + k) = *(r14 + k*8)
    # r14 = &A[i][0], so A[i][k] is at r14 + k*8
    movsd   (%r14, %rdx, 8), %xmm11  # xmm11 = A[i][k]

    # Load B[k][j] = *(B + k*nj + j)
    # B + k*nj + j, we have r11 = B base
    # Compute offset: (k * nj + j) * 8
    movq    %rdx, %rax
    imulq   %r13, %rax        # rax = k * nj
    addq    %rbx, %rax        # rax = k * nj + j
    leaq    (%r11, %rax, 8), %rax  # rax = &B[k][j]
    movsd   (%rax), %xmm12    # xmm12 = B[k][j]

    # Multiply and accumulate
    mulsd   %xmm12, %xmm11    # xmm11 = A[i][k] * B[k][j]
    addsd   %xmm11, %xmm10    # xmm10 += A[i][k] * B[k][j]

    incq    %rdx
    jmp     .Lloop_k

    .Lend_k:
    # xmm10 = sum_{k} A[i][k] * B[k][j] = (A*B)[i][j]

    # Load C[i][j] = *(C + i*nj + j) = *(r15 + j*8)
    leaq    (%r15, %rbx, 8), %rax
    movsd   (%rax), %xmm11    # xmm11 = C[i][j]

    # C[i][j] = alpha * (A*B)[i][j] + beta * C[i][j]
    # xmm8 = alpha, xmm9 = beta
    mulsd   %xmm10, %xmm12    # xmm12 = alpha * (A*B)[i][j]
    mulsd   %xmm11, %xmm13    # xmm13 = beta * C[i][j]
    addsd   %xmm13, %xmm12    # xmm12 = alpha*(A*B)[i][j] + beta*C[i][j]

    # Store back to C[i][j]
    movsd   %xmm12, (%rax)

    # Increment j
    incq    %rbx
    jmp     .Lloop_j

    .Lend_j:
    # Increment i
    incq    %rax
    jmp     .Lloop_i

    .Lend_i:
    # Restore saved xmm registers
    movsd   0(%rsp),  %xmm8
    movsd   8(%rsp),  %xmm9
    movsd   16(%rsp), %xmm10
    movsd   24(%rsp), %xmm11
    addq    $32, %rsp

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack, "", @progbits
