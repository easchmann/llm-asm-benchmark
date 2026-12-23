    .text
    .globl trmm
    .type trmm, @function

trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # System V x86-64:
    #   %rdi = m
    #   %rsi = n
    #   %xmm0 = alpha
    #   %rdx = A
    #   %rcx = B
    #
    # B = alpha * A^T * B
    # A is m x m unit lower triangular, B is m x n, both row-major.
    #
    # (A^T * B)[i][j] = sum_{k=0}^{m-1} A[k][i] * B[k][j]
    # Since A is unit lower triangular: A[k][i] = 1 if k==i, A[k][i] if k>i, 0 if k<i.
    # So: (A^T * B)[i][j] = B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    #
    # We compute in-place, processing rows i from 0 to m-1.
    # When processing row i, rows i+1..m-1 of B are still unmodified.

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # alpha is in xmm0

    xorq    %rax, %rax      # i = 0

.Louter:
    cmpq    %r12, %rax
    jge     .Lend

    # Compute pointer to B[i]: B + i*n*8
    movq    %rax, %rbx
    imulq   %r13, %rbx
    shlq    $3, %rbx
    addq    %r15, %rbx      # rbx = &B[i][0]

    # k loop: k = i+1 to m-1
    movq    %rax, %rcx
    addq    $1, %rcx

.Lkloop:
    cmpq    %r12, %rcx
    jge     .Lkdone

    # Load A[k][i] = A[k*m + i]
    movq    %rcx, %r8
    imulq   %r12, %r8
    addq    %rax, %r8
    shlq    $3, %r8
    addq    %r14, %r8       # r8 = &A[k][i]
    movsd   (%r8), %xmm1    # xmm1 = A[k][i]

    # Compute pointer to B[k]: B + k*n*8
    movq    %rcx, %r9
    imulq   %r13, %r9
    shlq    $3, %r9
    addq    %r15, %r9       # r9 = &B[k][0]

    # Accumulate: B[i][j] += A[k][i] * B[k][j] for all j
    # Use vectorized loops for efficiency
    xorq    %r10, %r10      # r10 = byte offset
    movq    %r13, %r11      # r11 = n (remaining elements)

.Linner:
    cmpq    $4, %r11
    jl      .Linner_tail

    # Process 4 doubles at a time using SSE2
    # Load 4 doubles from B[k]
    movupd  (%r9,%r10), %xmm2
    movupd  16(%r9,%r10), %xmm3

    # Multiply by A[k][i]
    mulpd   %xmm1, %xmm2
    mulpd   %xmm1, %xmm3

    # Load current B[i] values
    movupd  (%rbx,%r10), %xmm4
    movupd  16(%rbx,%r10), %xmm5

    # Add
    addpd   %xmm2, %xmm4
    addpd   %xmm3, %xmm5

    # Store back to B[i]
    movupd  %xmm4, (%rbx,%r10)
    movupd  %xmm5, 16(%rbx,%r10)

    addq    $32, %r10
    subq    $4, %r11
    jmp     .Linner

.Linner_tail:
    testq   %r11, %r11
    je      .Lknext

.Linner_scalar:
    movsd   (%r9,%r10), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rbx,%r10), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rbx,%r10)
    addq    $8, %r10
    decq    %r11
    jne     .Linner_scalar

.Lknext:
    incq    %rcx
    jmp     .Lkloop

.Lkdone:
    # Scale row i by alpha
    xorq    %r10, %r10      # r10 = byte offset
    movq    %r13, %r11      # r11 = n

.Lscale:
    cmpq    $4, %r11
    jl      .Lscale_tail

    movupd  (%rbx,%r10), %xmm2
    movupd  16(%rbx,%r10), %xmm3
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    movupd  %xmm2, (%rbx,%r10)
    movupd  %xmm3, 16(%rbx,%r10)

    addq    $32, %r10
    subq    $4, %r11
    jmp     .Lscale

.Lscale_tail:
    testq   %r11, %r11
    je      .Lnext_i

.Lscale_scalar:
    movsd   (%rbx,%r10), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rbx,%r10)
    addq    $8, %r10
    decq    %r11
    jne     .Lscale_scalar

.Lnext_i:
    incq    %rax
    jmp     .Louter

.Lend:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
