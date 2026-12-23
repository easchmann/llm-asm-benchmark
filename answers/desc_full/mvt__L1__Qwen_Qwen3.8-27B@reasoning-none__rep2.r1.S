    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# System V AMD64 calling convention:
#   %rdi = n
#   %rsi = x1
#   %rdx = x2
#   %rcx = y_1
#   %r8  = y_2
#   %r9  = A

mvt:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Save arguments to callee-saved registers
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    movq    %r8,  %rbx      # rbx  = y_2
    # %r9 = A (keep in r9)

    # Check if n is 0
    testq   %r12, %r12
    je      .Lmvt_done

    # ================================================================
    # Part 1: For i = 0..n-1:
    #   x1[i] += sum_{j=0}^{n-1} A[i*n + j] * y_1[j]
    # ================================================================

    xorq    %rdi, %rdi      # i = 0

.Lpart1_outer:
    cmpq    %r12, %rdi
    je      .Lpart1_done

    # Compute dot product for row i
    # A_row_ptr = A + i * n * 8
    movq    %rdi, %rax
    imulq   %r12, %rax
    shlq    $3, %rax        # rax = i * n * 8
    addq    %r9, %rax       # rax = &A[i*n]

    # y1_ptr starts at y_1
    movq    %r15, %rcx      # rcx = y_1

    # j = 0, process n elements
    movq    $0, %rdx        # rdx = j

    # Scalar dot product accumulator
    vpxor   %xmm0, %xmm0, %xmm0   # xmm0 = 0.0

.Lpart1_inner:
    cmpq    %r12, %rdx
    je      .Lpart1_add_to_x1

    # Load A[i*n + j] and y_1[j], multiply and add to accumulator
    vmovsd  (%rax), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rax        # advance A pointer
    addq    $8, %rcx        # advance y_1 pointer
    incq    %rdx
    jmp     .Lpart1_inner

.Lpart1_add_to_x1:
    # Add result to x1[i]
    # x1[i] is at x1 + i * 8
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %r13, %rax      # rax = &x1[i]

    vmovsd  (%rax), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)

    incq    %rdi
    jmp     .Lpart1_outer

.Lpart1_done:

    # ================================================================
    # Part 2: For i = 0..n-1:
    #   x2[i] += sum_{j=0}^{n-1} A[j*n + i] * y_2[j]
    # ================================================================

    xorq    %rdi, %rdi      # i = 0

    # Precompute stride for column access: n * 8 bytes
    movq    %r12, %r8       # r8 = n
    shlq    $3, %r8         # r8 = n * 8 (stride in bytes for A)

.Lpart2_outer:
    cmpq    %r12, %rdi
    je      .Lmvt_done

    # Compute dot product for column i
    # A[j*n + i] = A + i + j * n * 8
    # Start: j=0, so A[0*n + i] = A + i*8
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %r9, %rax       # rax = &A[0*n + i] = &A[i]

    # y2_ptr starts at y_2
    movq    %rbx, %rcx      # rcx = y_2

    # j = 0, process n elements
    movq    $0, %rdx        # rdx = j

    # Scalar dot product accumulator
    vpxor   %xmm0, %xmm0, %xmm0   # xmm0 = 0.0

.Lpart2_inner:
    cmpq    %r12, %rdx
    je      .Lpart2_add_to_x2

    # Load A[j*n + i] and y_2[j], multiply and add to accumulator
    vmovsd  (%rax), %xmm1
    vmulsd  (%rcx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    %r8, %rax       # advance A pointer by stride
    addq    $8, %rcx        # advance y_2 pointer
    incq    %rdx
    jmp     .Lpart2_inner

.Lpart2_add_to_x2:
    # Add result to x2[i]
    # x2[i] is at x2 + i * 8
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %r14, %rax      # rax = &x2[i]

    vmovsd  (%rax), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)

    incq    %rdi
    jmp     .Lpart2_outer

.Lmvt_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

    .size mvt, .-mvt
