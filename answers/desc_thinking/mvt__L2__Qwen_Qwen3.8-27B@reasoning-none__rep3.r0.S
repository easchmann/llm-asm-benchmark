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
# We need to compute:
#   x1[i] += sum_j A[i,j] * y_1[j]
#   x2[i] += sum_j A[j,i] * y_2[j]   (A^T times y_2)
#
# Strategy:
# For each i (0..n-1):
#   Load y_1[0..n-1] (or process in chunks)
#   Compute dot product of A row i with y_1, add to x1[i]
#   For x2[i], we need column i of A dotted with y_2.
#   Since A is row-major, A[j,i] = A[j*n + i], so column i is a strided access.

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

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # x1
    movq    %rdx, %r14      # x2
    movq    %rcx, %r15      # y_1
    # y_2 is in %r8, A is in %r9 - keep them

    # If n == 0, just return
    testq   %r12, %r12
    je      .L_done

    # We'll iterate i from 0 to n-1
    # For each i:
    #   x1[i] += dot(A[i*n .. i*n+n-1], y_1[0..n-1])
    #   x2[i] += dot(A[0*n+i, 1*n+i, ..., (n-1)*n+i], y_2[0..n-1])

    # Let's use a loop over i
    movq    $0, %rbx        # i

.L_outer_loop:
    cmpq    %rbx, %r12
    je      .L_done

    # --- Compute x1[i] += A[i,:] dot y_1 ---
    # Row i of A starts at A + i*n*8 (bytes)
    movq    %rbx, %rax
    imulq   %r12, %rax      # rax = i * n
    shlq    $3, %rax        # multiply by 8 (sizeof(double))
    leaq    (%r9, %rax), %r11   # r11 = &A[i*n] = start of row i

    # Now compute dot product of n doubles: row i of A with y_1
    # We can use a simple scalar loop or unroll. Let's do a scalar loop for correctness.
    # Actually, let's use a more efficient approach with some unrolling.

    movq    %rbx, %rax      # j = 0
    movsd   (%r13, %rbx, 8), %xmm6   # x1[i] in xmm6

    # Loop to compute dot product of A[i,j] * y_1[j] for j=0..n-1
    # We'll accumulate in xmm7
    xorps   %xmm7, %xmm7    # sum = 0.0

.L_x1_dot_loop:
    cmpq    %r12, %rax
    je      .L_x1_dot_done
    # Load A[i,j] and y_1[j]
    movsd   (%r11, %rax, 8), %xmm8   # A[i,j]
    movsd   (%r15, %rax, 8), %xmm9   # y_1[j]
    mulsd   %xmm9, %xmm8
    addsd   %xmm8, %xmm7
    incq    %rax
    jmp     .L_x1_dot_loop

.L_x1_dot_done:
    # x1[i] += sum
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%r13, %rbx, 8)

    # --- Compute x2[i] += A^T[i,:] dot y_2 = sum_j A[j,i] * y_2[j] ---
    # A[j,i] is at A + j*n + i, so address = A + (j*n + i) * 8
    # = A + j*n*8 + i*8
    # Base: A + i*8, stride: n*8

    movq    %rbx, %rax      # j = 0
    movsd   (%r14, %rbx, 8), %xmm6   # x2[i]

    xorps   %xmm7, %xmm7    # sum = 0.0

.L_x2_dot_loop:
    cmpq    %r12, %rax
    je      .L_x2_dot_done
    # Compute address of A[j, i] = A + (j*n + i)*8
    movq    %rax, %rcx
    imulq   %r12, %rcx      # rcx = j * n
    addq    %rbx, %rcx      # rcx = j*n + i
    shlq    $3, %rcx        # multiply by 8
    movsd   (%r9, %rcx), %xmm8   # A[j,i]
    movsd   (%r8, %rax, 8), %xmm9   # y_2[j]
    mulsd   %xmm9, %xmm8
    addsd   %xmm8, %xmm7
    incq    %rax
    jmp     .L_x2_dot_loop

.L_x2_dot_done:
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
