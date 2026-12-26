    .text
    .globl mvt
    .type mvt, @function

mvt:
    # void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
    # %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %rbx      # n
    movq    %rsi, %r12      # x1
    movq    %rdx, %r13      # x2
    movq    %rcx, %r14      # y_1
    movq    %r8,  %r15      # y_2
    movq    %r9,  %rax      # A

    cmpq    %rbx, $0
    je      .Lmvt_done

    # Outer loop: i from 0 to n-1
    xorq    %rbp, %rbp      # i = 0

.Lmvt_outer:
    # rbp = i
    # Compute y1_i = y_1[i]
    leaq    (%r14, %rbp, 8), %rsi
    movsd   (%rsi), %xmm0   # xmm0 = y1_i

    # Compute y2_i = y_2[i]
    leaq    (%r15, %rbp, 8), %rsi
    movsd   (%rsi), %xmm1   # xmm1 = y2_i

    # Pointer to row i of A: A + i*n
    imulq   %rbx, %rbp, %rdi    # rdi = i * n
    leaq    (%rax, %rdi, 8), %rdi  # rdi = A + i*n (pointer to row)

    # Accumulator for dot product
    xorps   %xmm2, %xmm2      # acc = 0

    # Inner loop: j from 0 to n-1
    xorq    %rcx, %rcx        # j = 0

.Lmvt_inner:
    # rdi = pointer to A[i][j] (we'll increment)
    # rax = A pointer (saved, but rdi is row pointer)
    # Load A[i][j]
    movsd   (%rdi), %xmm3

    # acc += A[i][j] * y1_i
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2

    # x2[j] += A[i][j] * y2_i
    # Need A[i][j] again
    movsd   (%rdi), %xmm3
    mulsd   %xmm1, %xmm3

    leaq    (%r13, %rcx, 8), %rsi   # x2 + j*8
    movsd   (%rsi), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rsi)

    # Increment
    addq    $8, %rdi
    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lmvt_inner

    # x1[i] += acc
    leaq    (%r12, %rbp, 8), %rsi   # x1 + i*8
    movsd   (%rsi), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rsi)

    # Next i
    incq    %rbp
    cmpq    %rbx, %rbp
    jl      .Lmvt_outer

.Lmvt_done:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size mvt, .-mvt
