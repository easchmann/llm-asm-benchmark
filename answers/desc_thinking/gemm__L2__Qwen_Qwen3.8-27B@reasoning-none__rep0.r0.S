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
    # We need to compute C = alpha * A * B + beta * C
    # where A is ni x nk, B is nk x nj, C is ni x nj (all row-major)
    #
    # Strategy: For each i, j, compute C[i][j] = alpha * (sum over k of A[i][k] * B[k][j]) + beta * C[i][j]
    #
    # Since we can't use AVX-512, we'll use scalar or SSE2 operations.
    # Let's use a simple triple-loop approach.
    #
    # To save stack space and keep it simple, we'll use the following registers:
    #   %rax, %rbx, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11, %r12, %r13, %r14, %r15 for integers
    #   %xmm0, %xmm1, ... %xmm15 for doubles
    #
    # But we need to preserve the caller's registers. The System V ABI says:
    #   Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11, xmm0-7
    #   Callee-saved: rbp, rsp, r12-r15, xmm15-xmm8
    #
    # We need to save the parameters. Let's first save them to the stack or callee-saved registers.
    #
    # Let's plan:
    #   Save: alpha, beta, ni, nj, nk, C, A, B
    #   We'll use callee-saved registers r12, r13, r14, r15, and stack for others.

    # Push rbp and set up stack frame
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp  # 64 bytes for local variables

    # Save parameters
    # %rdi = ni
    movq    %rdi, %r12
    # %rsi = nj
    movq    %rsi, %r13
    # %rdx = nk
    movq    %rdx, %r14
    # %rcx = C
    movq    %rcx, %r15
    # %r8 = A
    movq    %r8, 32(%rsp)
    # %r9 = B
    movq    %r9, 40(%rsp)
    # %xmm0 = alpha
    movsd   %xmm0, 48(%rsp)
    # %xmm1 = beta
    movsd   %xmm1, 56(%rsp)

    # r12 = ni, r13 = nj, r14 = nk, r15 = C
    # A is at 32(%rsp), B is at 40(%rsp)
    # alpha is at 48(%rsp), beta is at 56(%rsp)

    # Loop over i from 0 to ni-1
    movq    $0, %rax        # i = 0

    .Lloop_i:
    cmpq    %rax, %r12
    jge     .Lend_i

    # For each i, loop over j from 0 to nj-1
    movq    $0, %rbx        # j = 0

    .Lloop_j:
    cmpq    %rbx, %r13
    jge     .Lend_j

    # For each (i, j), compute dot product of A[i, :] and B[:, j]
    # Sum over k from 0 to nk-1 of A[i][k] * B[k][j]
    # A[i][k] is at A + i*nk + k
    # B[k][j] is at B + k*nj + j
    # C[i][j] is at C + i*nj + j

    # Compute base pointers
    # A_row_i = A + i * nk
    # B_col_j = B + j
    # C_ij = C + i * nj + j

    # Load A pointer
    movq    32(%rsp), %rcx  # rcx = A

    # Compute A + i * nk
    imulq   %r14, %rax, %r8 # r8 = i * nk
    leaq    (%rcx, %r8), %rcx  # rcx = A + i * nk

    # Compute C + i * nj + j
    # First compute i * nj
    imulq   %r13, %rax, %r10  # r10 = i * nj
    # Then add j
    addq    %rbx, %r10        # r10 = i * nj + j
    # C + r10
    leaq    (%r15, %r10), %r11  # r11 = &C[i][j]

    # B pointer: B + j
    movq    40(%rsp), %r10  # r10 = B
    leaq    (%r10, %rbx), %r10  # r10 = B + j

    # Now compute dot product
    # sum = 0
    xorpd   %xmm2, %xmm2   # xmm2 = 0.0 (accumulator)

    # Loop over k from 0 to nk-1
    movq    $0, %r8         # k = 0

    .Lloop_k:
    cmpq    %r8, %r14
    jge     .Lend_k

    # Load A[i][k] = *(A + i*nk + k) = *(rcx + k*8)
    # rcx points to A[i][0], so A[i][k] is at rcx + k*8
    movsd   (%rcx, %r8, 8), %xmm3  # xmm3 = A[i][k]

    # Load B[k][j] = *(B + k*nj + j) = *(B + j + k*nj)
    # r10 points to B[0][j], so B[k][j] is at r10 + k*nj*8
    # We need to compute k * nj
    imulq   %r13, %r8, %r9  # r9 = k * nj
    # But we need r8 still, so use a temp
    # Actually, let's recompute: B[k][j] is at B + (k*nj + j)*8
    # We have r10 = B + j, so B[k][j] is at r10 + k*nj*8
    # So: r10 + (k*nj)*8
    movq    %r8, %r9
    imulq   %r13, %r9       # r9 = k * nj
    leaq    (%r10, %r9, 8), %r9  # r9 = &B[k][j]
    movsd   (%r9), %xmm4     # xmm4 = B[k][j]

    # Multiply and add
    mulsd   %xmm4, %xmm3     # xmm3 = A[i][k] * B[k][j]
    addsd   %xmm3, %xmm2     # xmm2 += A[i][k] * B[k][j]

    # Increment k
    incq    %r8
    jmp     .Lloop_k

    .Lend_k:
    # Now xmm2 = sum of A[i][k] * B[k][j] for k=0..nk-1

    # Load C[i][j]
    movsd   (%r11), %xmm3    # xmm3 = C[i][j]

    # Load alpha and beta
    movsd   48(%rsp), %xmm4  # xmm4 = alpha
    movsd   56(%rsp), %xmm5  # xmm5 = beta

    # C[i][j] = alpha * (A*B)[i][j] + beta * C[i][j]
    mulsd   %xmm2, %xmm4     # xmm4 = alpha * (A*B)[i][j]
    mulsd   %xmm3, %xmm5     # xmm5 = beta * C[i][j]
    addsd   %xmm5, %xmm4     # xmm4 = alpha*(A*B)[i][j] + beta*C[i][j]

    # Store back to C[i][j]
    movsd   %xmm4, (%r11)

    # Increment j
    incq    %rbx
    jmp     .Lloop_j

    .Lend_j:
    # Increment i
    incq    %rax
    jmp     .Lloop_i

    .Lend_i:
    # Restore stack frame
    addq    $64, %rsp
    popq    %rbp
    ret

    .section .note.GNU-stack, "", @progbits
