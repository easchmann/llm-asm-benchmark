# x86-64 assembly implementation of GEMM
# C = alpha * A * B + beta * C
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major
# System V calling convention for:
#   void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
#
# Arguments:
#   %rdi = ni
#   %rsi = nj
#   %rdx = nk
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rcx = C
#   %r8  = A
#   %r9  = B

    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers: rbx, r12-r15, rbp
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp    # Local space for alpha, beta and alignment

    # Save arguments to callee-saved registers
    movq    %rdi, %r12       # r12 = ni
    movq    %rsi, %r13       # r13 = nj
    movq    %rdx, %r14       # r14 = nk
    movq    %rcx, %r15       # r15 = C
    movq    %r8, %r10        # r10 = A (r10 is caller-saved, ok to use)
    movq    %r9, %r11        # r11 = B (r11 is caller-saved, ok to use)

    # Save alpha and beta to stack
    movsd   %xmm0, (%rsp)    # alpha
    movsd   %xmm1, 8(%rsp)   # beta

    # Load alpha and beta into xmm registers for use in epilogue
    movsd   (%rsp), %xmm1    # xmm1 = alpha
    movsd   8(%rsp), %xmm2   # xmm2 = beta

    # Main loops:
    # for i = 0 to ni-1:
    #   for j = 0 to nj-1:
    #     sum = 0
    #     for k = 0 to nk-1:
    #       sum += A[i][k] * B[k][j]
    #     C[i][j] = alpha * sum + beta * C[i][j]

    # Register allocation for loops:
    # %r12 = ni, %r13 = nj, %r14 = nk
    # %r10 = A, %r11 = B, %r15 = C
    # %rbx = i, %rax = j, %r8 = k

    xorl    %ebx, %ebx        # i = 0
    .Lgemm_loop_i:
    cmpq    %r12, %rbx
    jge     .Lgemm_done

    xorl    %eax, %eax        # j = 0
    .Lgemm_loop_j:
    cmpq    %r13, %rax
    jge     .Lgemm_next_i

    # Compute dot product: sum = A[i,:] · B[:,j]
    xorl    %r8d, %r8d        # k = 0
    pxor    %xmm0, %xmm0      # sum = 0.0

    .Lgemm_loop_k:
    cmpq    %r14, %r8
    jge     .Lgemm_end_k

    # Compute A[i][k]: A + i*nk + k
    movq    %rbx, %rcx        # i
    imulq   %r14, %rcx        # i * nk
    addq    %r8, %rcx         # + k
    shlq    $3, %rcx          # * 8
    addq    %r10, %rcx        # A + (i*nk + k) * 8

    # Compute B[k][j]: B + k*nj + j
    movq    %r8, %rdx         # k
    imulq   %r13, %rdx        # k * nj
    addq    %rax, %rdx        # + j
    shlq    $3, %rdx          # * 8
    addq    %r11, %rdx        # B + (k*nj + j) * 8

    # Load, multiply, accumulate
    movsd   (%rcx), %xmm3     # A[i][k]
    movsd   (%rdx), %xmm4     # B[k][j]
    mulsd   %xmm4, %xmm3      # A[i][k] * B[k][j]
    addsd   %xmm3, %xmm0      # sum += product

    incq    %r8
    jmp     .Lgemm_loop_k

    .Lgemm_end_k:
    # C[i][j] = alpha * sum + beta * C[i][j]
    # Compute C[i][j]: C + i*nj + j
    movq    %rbx, %rcx        # i
    imulq   %r13, %rcx        # i * nj
    addq    %rax, %rcx        # + j
    shlq    $3, %rcx          # * 8
    addq    %r15, %rcx        # C + (i*nj + j) * 8

    movsd   (%rcx), %xmm3     # C[i][j]
    mulsd   %xmm2, %xmm3      # beta * C[i][j]
    mulsd   %xmm1, %xmm0      # alpha * sum
    addsd   %xmm3, %xmm0      # alpha*sum + beta*C[i][j]
    movsd   %xmm0, (%rcx)     # store back to C[i][j]

    incq    %rax
    jmp     .Lgemm_loop_j

    .Lgemm_next_i:
    incq    %rbx
    jmp     .Lgemm_loop_i

    .Lgemm_done:
    # Epilogue: restore stack and registers
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
