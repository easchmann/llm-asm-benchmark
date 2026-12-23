    .text
    .globl gemm
    .p2align 4

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    # Save XMM registers 0-7 (callee-saved are 0-5, but 6-7 are caller-saved; 
    # System V says 0-5 are callee-saved for XMM, 6-15 are caller-saved)
    # Actually, let me double-check: System V AMD64 ABI:
    # XMM0-XMM5: callee-saved
    # XMM6-XMM15: caller-saved
    # So we only need to save xmm0-xmm5

    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movdqa  %xmm2, 16(%rsp)
    movdqa  %xmm3, 24(%rsp)
    movdqa  %xmm4, 32(%rsp)
    movdqa  %xmm5, 40(%rsp)

    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rcx = C (double*)
    # %r8  = A (const double*)
    # %r9  = B (const double*)

    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = C
    movq    %r8,  %r10      # r10 = A
    movq    %r9,  %r11      # r11 = B
    movsd   %xmm0, %xmm8    # xmm8 = alpha
    movsd   %xmm1, %xmm9    # xmm9 = beta

    xorq    %rax, %rax      # i = 0

.Lloop_i:
    cmpq    %r12, %rax
    jge     .Lend_i

    # For row i, compute:
    # A row pointer: A + i * nk
    # C row pointer: C + i * nj
    movq    %rax, %rbx
    imulq   %r14, %rbx
    leaq    (%r10, %rbx, 8), %rbx   # rbx = &A[i*nk]

    movq    %rax, %r12
    imulq   %r13, %r12
    leaq    (%r15, %r12, 8), %r12   # r12 = &C[i*nj]

    xorq    %rcx, %rcx      # j = 0

.Lloop_j:
    cmpq    %r13, %rcx
    jge     .Lend_j

    # Initialize accumulator for C[i][j]
    xorpd   %xmm10, %xmm10   # xmm10 = 0.0

    xorq    %rdx, %rdx      # k = 0

.Lloop_k:
    cmpq    %r14, %rdx
    jge     .Lend_k

    # Load A[i][k]
    movsd   (%rbx, %rdx, 8), %xmm11

    # Compute index for B[k][j] = k * nj + j
    movq    %rdx, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax

    # Load B[k][j]
    movsd   (%r11, %rax, 8), %xmm12

    # Multiply and accumulate
    mulsd   %xmm12, %xmm11
    addsd   %xmm11, %xmm10

    incq    %rdx
    jmp     .Lloop_k

.Lend_k:
    # C[i][j] = alpha * acc + beta * C[i][j]
    # Load current C[i][j]
    leaq    (%r12, %rcx, 8), %rax
    movsd   (%rax), %xmm13

    # Compute alpha * acc
    mulsd   %xmm8, %xmm10     # xmm10 = alpha * acc

    # Compute beta * C[i][j]
    mulsd   %xmm9, %xmm13     # xmm13 = beta * C[i][j]

    # Add them
    addsd   %xmm13, %xmm10    # xmm10 = alpha*acc + beta*C[i][j]

    # Store back
    movsd   %xmm10, (%rax)

    incq    %rcx
    jmp     .Lloop_j

.Lend_j:
    incq    %rax
    jmp     .Lloop_i

.Lend_i:
    # Restore XMM registers
    movsd   0(%rsp),  %xmm0
    movsd   8(%rsp),  %xmm1
    movdqa  16(%rsp), %xmm2
    movdqa  24(%rsp), %xmm3
    movdqa  32(%rsp), %xmm4
    movdqa  40(%rsp), %xmm5

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack, "", @progbits
