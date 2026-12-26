.text
.global trmm
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # Arguments (System V AMD64 ABI):
    #   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    #
    # Computes: B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
    # A: m x m unit lower triangular (row-major). Access A[k][i] for k > i.
    # B: m x n (row-major), input/output.
    # m, n >= 1. A and B do not overlap.
    #
    # Register assignment (callee-saved preserved):
    #   r13 = m, r14 = n, r15 = A, r12 = B
    #   rbp = i (outer loop index, m-1 down to 0)
    #   rbx = j (column index, step 4)
    #   r8  = ptr to B[k][j] (current k-row in B)
    #   r9  = ptr to B[i][j] (current i-row in B)
    #   r10 = ptr to A[k][i] (current element in column i of A)
    #   r11 = end ptr for A column i (A + m*m + i)
    #   ymm10 = broadcasted alpha
    #   ymm0  = B[i][j..j+3] / result
    #   ymm1  = accumulator for sum
    #   ymm2  = broadcasted A[k][i]
    #   ymm3  = B[k][j..j+3]

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13        # m
    movq    %rsi, %r14        # n
    movq    %rdx, %r15        # A
    movq    %rcx, %r12        # B

    # Broadcast alpha to ymm10
    vmovsd  %xmm0, %xmm10     # xmm10 = alpha
    vbroadcastsd %xmm10, %ymm10

    testq   %r13, %r13
    jle     .L_return         # m >= 1 per spec, but safe

    movq    %r13, %rbp
    decq    %rbp              # i = m - 1

.L_outer_loop:                # Loop i from m-1 down to 0
    # r9 = &B[i][0] = B + i * n
    movq    %rbp, %rax
    imulq   %r14, %rax
    leaq    (%r12,%rax,8), %r9

    xorq    %rbx, %rbx                # j = 0

.L_col_loop:
    cmpq    %r14, %rbx
    jge     .L_next_i

    # Load B[i][j..j+3] (unaligned, handles partial vector at end via masked load/store if needed, but spec says n>=1, no alignment guarantee. Using vmovupd assumes valid memory access up to j+3. If n not multiple of 4, last iter reads/writes out of bounds. Correctness requires handling remainder.)
    # Since n is arbitrary, we must handle non-multiples of 4.
    # Check remaining columns.
    movq    %r14, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jge     .L_col_vector

    # Scalar remainder loop for last 1-3 columns
.L_col_scalar:
    cmpq    %r14, %rbx
    jge     .L_next_i

    # Load B[i][j]
    vmovsd  (%r9,%rbx,8), %xmm0

    # Accumulator = 0
    vxorpd  %xmm1, %xmm1, %xmm1

    # Setup k-loop pointers
    leaq    1(%rbp), %rax
    imulq   %r13, %rax
    addq    %rbp, %rax
    leaq    (%r15,%rax,8), %r10       # r10 = &A[i+1][i]

    movq    %r13, %rax
    imulq   %r13, %rax
    addq    %rbp, %rax
    leaq    (%r15,%rax,8), %r11       # r11 = end

    leaq    1(%rbp), %rax
    imulq   %r14, %rax
    leaq    (%r12,%rax,8), %r8        # r8 = &B[i+1][0]

.L_k_loop_scalar:
    cmpq    %r11, %r10
    jge     .L_k_loop_scalar_end

    vmovsd  (%r10), %xmm2
    vmovsd  (%r8,%rbx,8), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm1

    addq    %r13, %r10
    addq    %r14, %r8
    jmp     .L_k_loop_scalar

.L_k_loop_scalar_end:
    vaddsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm10, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%rbx,8)

    incq    %rbx
    jmp     .L_col_scalar

.L_col_vector:
    # Vector path (4 doubles)
    vmovupd (%r9,%rbx,8), %ymm0

    vxorpd  %ymm1, %ymm1, %ymm1

    leaq    1(%rbp), %rax
    imulq   %r13, %rax
    addq    %rbp, %rax
    leaq    (%r15,%rax,8), %r10

    movq    %r13, %rax
    imulq   %r13, %rax
    addq    %rbp, %rax
    leaq    (%r15,%rax,8), %r11

    leaq    1(%rbp), %rax
    imulq   %r14, %rax
    leaq    (%r12,%rax,8), %r8

.L_k_loop_vector:
    cmpq    %r11, %r10
    jge     .L_k_loop_vector_end

    vmovsd  (%r10), %xmm2
    vbroadcastsd %xmm2, %ymm2

    vmovupd (%r8,%rbx,8), %ymm3

    vfmadd231pd %ymm3, %ymm2, %ymm1

    addq    %r13, %r10
    addq    %r14, %r8
    jmp     .L_k_loop_vector

.L_k_loop_vector_end:
    vaddpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm10, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rbx,8)

    addq    $4, %rbx
    jmp     .L_col_loop

.L_next_i:
    testq   %rbp, %rbp
    jz      .L_return
    decq    %rbp
    jmp     .L_outer_loop

.L_return:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
