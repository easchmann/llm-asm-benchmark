# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# System V calling convention:
#   %rdi = n
#   %rsi = x1 (double*)
#   %rdx = x2 (double*)
#   %rcx = y_1 (const double*)
#   %r8  = y_2 (const double*)
#   %r9  = A (const double*)
#
# Computes:
#   x1 = x1 + A * y_1
#   x2 = x2 + A^T * y_2

    .text
    .globl mvt
    .type mvt, @function

mvt:
    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # %rdi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    # %r8 = y_2, %r9 = A remain in their registers

    # If n == 0, just return
    testq   %r12, %r12
    je      .L_done

    # Iterate i from 0 to n-1
    xorq    %rbx, %rbx      # i = 0

.L_outer_loop:
    # Check if i >= n
    cmpq    %rbx, %r12
    jge     .L_done

    # --- Compute x1[i] += dot(A[i, :], y_1) ---
    # Row i of A starts at A + i*n elements = A + i*n*8 bytes
    movq    %rbx, %rax
    imulq   %r12, %rax      # rax = i * n (number of elements)
    shlq    $3, %rax        # rax = i * n * 8 (bytes)
    leaq    (%r9, %rax), %rax   # rax = pointer to A[i*n] = start of row i

    # Load current x1[i]
    movsd   (%r13, %rbx, 8), %xmm6   # xmm6 = x1[i]

    # Accumulate dot product in xmm7
    xorps   %xmm7, %xmm7    # xmm7 = 0.0

    # Inner loop over j = 0 to n-1
    xorq    %r11, %r11      # j = 0

.L_x1_inner_loop:
    cmpq    %r11, %r12
    jge     .L_x1_inner_done
    # Load A[i, j] = A[i*n + j]
    movsd   (%rax, %r11, 8), %xmm8   # A[i*n + j]
    # Load y_1[j]
    movsd   (%r15, %r11, 8), %xmm9   # y_1[j]
    # Multiply and add to accumulator
    mulsd   %xmm9, %xmm8
    addsd   %xmm8, %xmm7
    incq    %r11
    jmp     .L_x1_inner_loop

.L_x1_inner_done:
    # x1[i] += sum
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%r13, %rbx, 8)

    # --- Compute x2[i] += dot(column i of A, y_2) ---
    # A[j, i] = A[j*n + i], address = A + (j*n + i) * 8 bytes
    # For fixed i, as j varies: address = A + i*8 + j*(n*8)
    # Base: A + i*8, stride: n*8
    #
    # Precompute stride in bytes: n*8
    movq    %r12, %r10
    shlq    $3, %r10        # r10 = n * 8 (stride in bytes)

    # Base address: A + i*8
    leaq    (%r9, %rbx, 8), %rax   # rax = A + i*8

    # Load current x2[i]
    movsd   (%r14, %rbx, 8), %xmm6   # xmm6 = x2[i]

    # Accumulate dot product in xmm7
    xorps   %xmm7, %xmm7    # xmm7 = 0.0

    # Inner loop over j = 0 to n-1
    xorq    %r11, %r11      # j = 0

.L_x2_inner_loop:
    cmpq    %r11, %r12
    jge     .L_x2_inner_done
    # Load A[j, i]: address = rax + j * stride = rax + r11 * r10
    leaq    (%rax, %r11, 1), %rdx
    movq    %r10, %rax      # need to multiply r11 * r10
    # Better: use imul
    movq    %r11, %rax
    imulq   %r10, %rax      # rax = j * (n*8)
    leaq    (%r9, %rax, 1), %rdx
    leaq    (%rdx, %rbx, 8), %rdx  # rdx = A + j*n*8 + i*8
    movsd   (%rdx), %xmm8           # A[j, i]
    # Load y_2[j]
    movsd   (%r8, %r11, 8), %xmm9   # y_2[j]
    # Multiply and add to accumulator
    mulsd   %xmm9, %xmm8
    addsd   %xmm8, %xmm7
    incq    %r11
    jmp     .L_x2_inner_loop

.L_x2_inner_done:
    # x2[i] += sum
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%r14, %rbx, 8)

    # Next i
    incq    %rbx
    jmp     .L_outer_loop

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
