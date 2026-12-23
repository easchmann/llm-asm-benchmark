    .text
    .globl mvt
    .type mvt, @function

mvt:
    # void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
    #
    # System V x86-64 calling convention:
    #   %rdi = n
    #   %rsi = x1
    #   %rdx = x2
    #   %rcx = y_1
    #   %r8  = y_2
    #   %r9  = A
    #
    # Compute: x1 = x1 + A*y_1, x2 = x2 + A^T*y_2

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r11      # r11 = n
    movq    %rsi, %r12      # r12 = x1
    movq    %rdx, %r13      # r13 = x2
    movq    %rcx, %r14      # r14 = y_1
    movq    %r8,  %r15      # r15 = y_2
    movq    %r9,  %rbx      # rbx = A

    # n >= 1 per problem statement, but handle n=0 just in case
    testq   %r11, %r11
    je      .Lmvt_done

    xorl    %ecx, %ecx      # i = 0

.Lmvt_loop_i:
    # --- Compute row_sum = sum_j A[i*n + j] * y1[j] ---
    imulq   %r11, %rax      # rax = i * n
    addq    %rbx, %rax      # rax = &A[i*n] = pointer to row i
    movq    %rax, %r8       # r8 = row pointer

    xorl    %edx, %edx      # j = 0
    xorpd   %xmm4, %xmm4    # row_sum = 0.0

.Lmvt_row_loop:
    # xmm4 += A[i*n + j] * y1[j]
    movsd   (%r8, %rdx, 8), %xmm0     # xmm0 = row[j]
    mulsd   (%r14, %rdx, 8), %xmm0    # xmm0 = row[j] * y1[j]
    addsd   %xmm0, %xmm4              # row_sum += row[j] * y1[j]

    incq    %rdx
    cmpq    %r11, %rdx
    jl      .Lmvt_row_loop

    # x1[i] += row_sum
    movq    %rcx, %rax
    imulq   $8, %rax
    addsd   %xmm4, (%r12, %rax, 1)

    # --- Compute col_sum = sum_j A[j*n + i] * y2[j] ---
    xorl    %edx, %edx      # j = 0
    xorpd   %xmm5, %xmm5    # col_sum = 0.0

.Lmvt_col_loop:
    # Need A[j*n + i]
    movq    %r11, %rax
    imulq   %rdx, %rax      # rax = j * n
    addq    %rcx, %rax      # rax = j*n + i
    addq    %rbx, %rax      # rax = &A[j*n + i]
    movsd   (%rax), %xmm0   # xmm0 = A[j*n + i]
    mulsd   (%r15, %rdx, 8), %xmm0  # xmm0 = A[j*n+i] * y2[j]
    addsd   %xmm0, %xmm5            # col_sum += A[j*n+i] * y2[j]

    incq    %rdx
    cmpq    %r11, %rdx
    jl      .Lmvt_col_loop

    # x2[i] += col_sum
    movq    %rcx, %rax
    imulq   $8, %rax
    addsd   %xmm5, (%r13, %rax, 1)

    # i++
    incq    %rcx
    cmpq    %r11, %rcx
    jl      .Lmvt_loop_i

.Lmvt_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mvt, .-mvt
