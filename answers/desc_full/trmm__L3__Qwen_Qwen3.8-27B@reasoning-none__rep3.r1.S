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
    # A is m x m unit lower triangular
    # B is m x n, both row-major

    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Load arguments
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B
    movsd   %xmm0, -8(%rbp) # save alpha on stack

    # Main loop over i from 0 to m-1
    xorq    %rax, %rax      # i = 0
.Li_loop:
    cmpq    %r12, %rax
    jge     .Ldone          # if i >= m, done

    # For row i:
    #   result[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])

    # Compute pointer to B[i][0]: B + i * n * 8
    movq    %rax, %rbx
    imulq   %r13, %rbx
    shlq    $3, %rbx
    addq    %r15, %rbx      # rbx = B + i*n*8

    # k loop: k from i+1 to m-1
    movq    %rax, %rcx
    addq    $1, %rcx
.Lk_loop:
    cmpq    %r12, %rcx
    jge     .Lk_done        # if k >= m, done with k loop

    # Load A[k][i] = A[k*m + i]
    # Compute address: A + (k*m + i) * 8
    movq    %rcx, %r8
    imulq   %r12, %r8
    addq    %rax, %r8       # r8 = k*m + i
    shlq    $3, %r8
    addq    %r14, %r8       # r8 = A + (k*m+i)*8
    movsd   (%r8), %xmm1    # xmm1 = A[k][i]

    # Compute pointer to B[k][0]: B + k * n * 8
    movq    %rcx, %r9
    imulq   %r13, %r9
    shlq    $3, %r9
    addq    %r15, %r9       # r9 = B + k*n*8

    # For each j: B[i][j] += A[k][i] * B[k][j]
    # Process in groups of 4 using SSE2
    movq    %r13, %r10      # r10 = n (remaining elements)
    xorq    %r11, %r11      # r11 = offset

.Lj_inner:
    cmpq    $4, %r10
    jl      .Lj_remainder

    # Load 4 doubles from B[k][*]
    movupd  (%r9,%r11), %xmm2
    movupd  16(%r9,%r11), %xmm3

    # Multiply by A_val
    mulpd   %xmm1, %xmm2
    mulpd   %xmm1, %xmm3

    # Load existing B[i][*] values
    movupd  (%rbx,%r11), %xmm4
    movupd  16(%rbx,%r11), %xmm5

    # Add
    addpd   %xmm4, %xmm2
    addpd   %xmm5, %xmm3

    # Store back to B[i][*]
    movupd  %xmm2, (%rbx,%r11)
    movupd  %xmm3, 16(%rbx,%r11)

    addq    $32, %r11
    subq    $4, %r10
    jmp     .Lj_inner

.Lj_remainder:
    # Handle remaining 1-3 doubles
    testq   %r10, %r10
    je      .Lj_done

    # Process one at a time
.Lj_scalar:
    movsd   (%r9,%r11), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rbx,%r11), %xmm4
    addsd   %xmm4, %xmm2
    movsd   %xmm2, (%rbx,%r11)
    addq    $8, %r11
    decq    %r10
    jne     .Lj_scalar

.Lj_done:
    incq    %rcx
    jmp     .Lk_loop

.Lk_done:
    # Multiply B[i][*] by alpha
    movsd   -8(%rbp), %xmm0  # load alpha

    movq    %r13, %r10      # r10 = n
    xorq    %r11, %r11      # r11 = offset

.Lscale_inner:
    cmpq    $4, %r10
    jl      .Lscale_remainder

    movupd  (%rbx,%r11), %xmm2
    movupd  16(%rbx,%r11), %xmm3
    mulpd   %xmm0, %xmm2
    mulpd   %xmm0, %xmm3
    movupd  %xmm2, (%rbx,%r11)
    movupd  %xmm3, 16(%rbx,%r11)

    addq    $32, %r11
    subq    $4, %r10
    jmp     .Lscale_inner

.Lscale_remainder:
    testq   %r10, %r10
    je      .Lscale_done

.Lscale_scalar:
    movsd   (%rbx,%r11), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rbx,%r11)
    addq    $8, %r11
    decq    %r10
    jne     .Lscale_scalar

.Lscale_done:
    # Next i
    incq    %rax
    jmp     .Li_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
