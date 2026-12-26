# x86-64 Linux, System V ABI
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes: B = alpha * A^T * B
# where A is m x m unit lower triangular (row-major), B is m x n (row-major).
#
# System V ABI:
#   %rdi = m
#   %rsi = n
#   %xmm0 = alpha (double)
#   %rdx = A
#   %rcx = B

    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13      # r13 = m
    movq    %rsi, %r14      # r14 = n
    movq    %rdx, %r12      # r12 = A
    movq    %rcx, %rbx      # rbx = B

    # alpha is in %xmm0

    # Compute B_new[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B_old[k][j]
    # A is unit lower triangular: A[k][i] = 1 if k==i, stored value if k>i, 0 if k<i
    # So: B_new[i][j] = alpha * (B_old[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B_old[k][j])
    # Process i from 0 to m-1 (top to bottom) so that when computing row i,
    # rows i+1..m-1 still have their original values.

    # Outer loop: i = 0 to m-1
    xorl    %eax, %eax      # i = 0

.Louter_loop:
    cmpq    %r13, %rax
    jge     .Ldone

    # i is in %rax (zero-extended from %eax)
    movq    %rax, %r8       # r8 = i (64-bit)

    # Pointer to row i of B: B + i*n*8
    movq    %r8, %r9
    imulq   %r14, %r9       # r9 = i*n
    imulq   $8, %r9         # r9 = i*n*8
    leaq    (%rbx,%r9), %r9 # r9 = &B[i][0]

    # Inner loop over columns: j = 0 to n-1
    xorl    %ecx, %ecx      # j = 0

.Lcol_loop:
    cmpq    %r14, %rcx
    jge     .Lnext_row

    # j is in %rcx (zero-extended from %ecx)
    # Compute &B[i][j] = r9 + j*8
    movq    %rcx, %r10
    imulq   $8, %r10        # r10 = j*8
    leaq    (%r9,%r10), %r10 # r10 = &B[i][j]

    # Load B_old[i][j]
    movsd   (%r10), %xmm1   # xmm1 = B[i][j]

    # If i == m-1, no sum needed
    cmpq    %r13, %rax
    je      .Lstore_alpha

    # Accumulator = B[i][j]
    movsd   %xmm1, %xmm2    # xmm2 = B[i][j]

    # Loop over k = i+1 to m-1
    movq    %rax, %rdx
    incq    %rdx            # k = i+1

.Lk_loop:
    cmpq    %r13, %rdx
    jge     .Ldone_k

    # k is in %rdx
    # Compute &A[k][i] = A + (k*m + i)*8
    movq    %rdx, %r11
    imulq   %r13, %r11      # r11 = k*m
    addq    %rax, %r11      # r11 = k*m + i
    imulq   $8, %r11        # r11 = (k*m + i)*8
    leaq    (%r12,%r11), %r11 # r11 = &A[k][i]

    # Compute &B[k][j] = B + (k*n + j)*8
    movq    %rdx, %r15
    imulq   %r14, %r15      # r15 = k*n
    addq    %rcx, %r15      # r15 = k*n + j
    imulq   $8, %r15        # r15 = (k*n + j)*8
    leaq    (%rbx,%r15), %r15 # r15 = &B[k][j]

    # Load A[k][i] and B[k][j], multiply, add to accumulator
    movsd   (%r11), %xmm3   # xmm3 = A[k][i]
    movsd   (%r15), %xmm4   # xmm4 = B[k][j]
    mulsd   %xmm3, %xmm4    # xmm4 = A[k][i] * B[k][j]
    addsd   %xmm4, %xmm2    # xmm2 += A[k][i] * B[k][j]

    incq    %rdx
    jmp     .Lk_loop

.Ldone_k:
    # Multiply accumulator by alpha
    mulsd   %xmm0, %xmm2    # xmm2 = alpha * accumulator

    # Store back to B[i][j]
    movsd   %xmm2, (%r10)

    jmp     .Lnext_j

.Lstore_alpha:
    # B_new[i][j] = alpha * B[i][j]
    mulsd   %xmm0, %xmm1    # xmm1 = alpha * B[i][j]
    movsd   %xmm1, (%r10)

.Lnext_j:
    incq    %rcx
    jmp     .Lcol_loop

.Lnext_row:
    incq    %rax
    jmp     .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
