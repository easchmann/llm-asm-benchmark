# x86-64 Linux, System V ABI
# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes: B = alpha * A^T * B
# where A is m x m unit lower triangular (row-major), B is m x n (row-major).
#
# System V ABI:
#   %rdi = m
#   %rsi = n
#   %xmm0 = alpha (x87-style in xmm for doubles)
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

    # alpha is in %xmm0, keep it there

    # We need to compute B_new[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B_old[k][j]
    # because A^T[i][k] = A[k][i], and A is unit lower triangular so A[k][i] = 1 if k==i,
    # and A[k][i] is the stored value if k > i, and 0 if k < i.
    #
    # So: B_new[i][j] = alpha * ( A[i][i]*B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
    # Since A is unit lower triangular, A[i][i] = 1.
    # So: B_new[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
    #
    # We need to be careful: B is overwritten in place. But since we're computing
    # B_new[i][j] using B_old[k][j] for k >= i, and we process rows in order from
    # bottom to top (i from m-1 down to 0), when we compute row i, rows i+1..m-1
    # have already been overwritten with B_new values, not B_old. That's a problem.
    #
    # Wait, let me reconsider. B_new[i][j] depends on B_old[i][j] and B_old[k][j] for k>i.
    # If we process from bottom to top, when we compute row i, the entries B[k][j] for
    # k>i have already been modified to B_new[k][j], not B_old[k][j].
    #
    # So we need to process from top to bottom? Let's check:
    # B_new[0][j] = alpha * (B_old[0][j] + sum_{k=1}^{m-1} A[k][0]*B_old[k][j])
    # B_new[1][j] = alpha * (B_old[1][j] + sum_{k=2}^{m-1} A[k][1]*B_old[k][j])
    # ...
    #
    # If we process from top to bottom (i=0, 1, ..., m-1), then when computing row i,
    # we need B_old[k][j] for k>i, which haven't been modified yet. That works!
    #
    # So process i from 0 to m-1.
    #
    # For each row i:
    #   For each column j:
    #     acc = B[i][j]  (this is B_old[i][j])
    #     For k = i+1 to m-1:
    #       acc += A[k][i] * B[k][j]   (B[k][j] is still B_old[k][j] since k>i and we haven't modified row k yet)
    #     B[i][j] = alpha * acc
    #
    # This is correct because we only read B[k][j] for k > i, and we write B[i][j],
    # so there's no overlap between reads and writes within a row i computation.
    # And since we process i in increasing order, when we get to row i, rows 0..i-1
    # have been written but we don't read them, and rows i..m-1 still have original
    # values. We read row i and rows i+1..m-1, all still original. 

    # Outer loop: i = 0 to m-1
    xorl    %eax, %eax      # i = 0

.Louter_loop:
    cmpl    %eax, %r13d
    jge     .Ldone

    # i is in %eax (zero-extended to %rax)
    movl    %eax, %r8d     # r8 = i (as 32-bit for index calculations)

    # Pointer to row i of B: B + i*n*8
    leaq    0(%rbx), %r9   # r9 = B + i*n
    movq    %r14, %r10
    imulq   %r10, %r8
    imulq   $8, %r8
    addq    %rbx, %r8      # r8 = B + i*n (pointer to B[i][0])

    # We'll accumulate for each column j
    # Inner loop over columns: j = 0 to n-1
    xorl    %ecx, %ecx     # j = 0

.Lcol_loop:
    cmpl    %ecx, %r14d
    jge     .Lnext_row

    # Compute B_new[i][j] = alpha * (B_old[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B_old[k][j])
    
    # Load B_old[i][j]
    leaq    0(%r8), %rdi   # rdi = &B[i][j]
    movslq  %ecx, %rsi
    imulq   $8, %rsi
    addq    %r8, %rsi      # rsi = &B[i][j]
    movsd   (%rsi), %xmm1   # xmm1 = B[i][j]

    # If i == m-1, the sum is empty, so B_new[i][j] = alpha * B[i][j]
    cmpq    %r13, %rax
    je      .Lstore_alpha

    # Otherwise, add contributions from k = i+1 to m-1
    # Initialize accumulator with B[i][j]
    movsd   %xmm1, %xmm2   # xmm2 = accumulator = B[i][j]

    # Loop over k = i+1 to m-1
    leaq    1(%eax), %edx  # edx = i+1

.Lk_loop:
    cmpq    %r13, %rdx
    jge     .Ldone_k

    # edx = k
    # A[k][i] is at A + k*m + i
    movslq  %edx, %r11
    imulq   %r13, %r11
    addq    %r11, %r8
    imulq   $8, %r8
    leaq    0(%r12), %r15
    addq    %r8, %r15     # r15 = &A[k][i]
    
    # Wait, let me redo this. A[k][i] = A + (k*m + i)*8
    # We have k in %rdx, i in %eax (zero-extended), m in %r13
    movslq  %edx, %r11    # r11 = k
    imulq   %r13, %r11    # r11 = k*m
    movl    %eax, %esi
    addq    %r11, %r11    # no wait, r11 is already k*m as 64-bit
    # Actually: r11 = k * m, then add i
    movl    %eax, %esi    # esi = i
    addq    %rsi, %r11    # r11 = k*m + i
    imulq   $8, %r11      # r11 = (k*m + i) * 8
    leaq    0(%r12), %r15
    addq    %r11, %r15    # r15 = &A[k][i]

    # B_old[k][j] is at B + (k*n + j)*8
    movslq  %edx, %r11
    imulq   %r14, %r11    # r11 = k*n
    movslq  %ecx, %esi
    addq    %rsi, %r11    # r11 = k*n + j
    imulq   $8, %r11      # r11 = (k*n + j) * 8
    leaq    0(%rbx), %r15
    addq    %r11, %r15    # r15 = &B[k][j]
    
    # Oops, I reused r15. Let me use different registers.
    # Let me restart this more carefully.

.Lk_loop_fixed:
    # k is in %rdx, i in %eax, j in %ecx
    # Compute &A[k][i]:
    movslq  %edx, %r11      # r11 = k (64-bit)
    imulq   %r13, %r11      # r11 = k*m
    movl    %eax, %esi      # esi = i
    addq    %rsi, %r11      # r11 = k*m + i
    imulq   $8, %r11        # r11 = offset in bytes
    leaq    0(%r12), %r10   # r10 = &A[k][i]
    addq    %r11, %r10

    # Compute &B[k][j]:
    movslq  %edx, %r11
    imulq   %r14, %r11      # r11 = k*n
    movslq  %ecx, %esi      # esi = j
    addq    %rsi, %r11      # r11 = k*n + j
    imulq   $8, %r11        # r11 = offset in bytes
    leaq    0(%rbx), %r15   # r15 = &B[k][j]
    addq    %r11, %r15

    # Load A[k][i] and B[k][j], multiply, add to accumulator
    movsd   (%r10), %xmm3   # xmm3 = A[k][i]
    movsd   (%r15), %xmm4   # xmm4 = B[k][j]
    mulsd   %xmm3, %xmm4    # xmm4 = A[k][i] * B[k][j]
    addsd   %xmm4, %xmm2    # xmm2 += A[k][i] * B[k][j]

    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Lk_loop_fixed

.Ldone_k:
    # Multiply accumulator by alpha
    mulsd   %xmm0, %xmm2    # xmm2 = alpha * accumulator

    # Store back to B[i][j]
    leaq    0(%r8), %rdi
    movslq  %ecx, %rsi
    imulq   $8, %rsi
    addq    %r8, %rsi
    movsd   %xmm2, (%rsi)

    jmp     .Lnext_j

.Lstore_alpha:
    # B_new[i][j] = alpha * B[i][j]
    mulsd   %xmm0, %xmm1    # xmm1 = alpha * B[i][j]
    leaq    0(%r8), %rdi
    movslq  %ecx, %rsi
    imulq   $8, %rsi
    addq    %r8, %rsi
    movsd   %xmm1, (%rsi)

.Lnext_j:
    incl    %ecx
    jmp     .Lcol_loop

.Lnext_row:
    incl    %eax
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
