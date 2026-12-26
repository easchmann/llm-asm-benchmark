    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r12        # m
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B
    vmovsd  %xmm0, %xmm14     # alpha (use xmm14 as callee-saved across calls)

    # Main loop: for each column j of B
    xorq    %r8, %r8          # j = 0

.Lcolumn_loop:
    cmpq    %r13, %r8         # if j >= n, done
    jge     .Ldone

    # Compute B[:,j] = alpha * A^T * B[:,j]
    # For each row i of B (0..m-1):
    #   B[i,j] = alpha * (B[i,j] + sum_{k=0}^{i-1} A[k][i] * B[k,j])
    # Since A is unit lower triangular, A^T is upper triangular with ones on diagonal

    # We'll compute using rows of B, work on one row at a time
    xorq    %r9, %r9          # i = 0

.Lrow_loop:
    cmpq    %r12, %r9         # if i >= m, next column
    jge     .Lnext_col

    # Compute address of B[i,j] = B + (i*n + j)*8
    movq    %r9, %rax
    imulq   %r13, %rax        # i*n
    addq    %r8, %rax         # i*n + j
    leaq    (%r15,%rax,8), %r10  # address of B[i,j]

    # Load B[i,j] and multiply by alpha
    vmovsd  (%r10), %xmm0     # load B[i,j]
    vmulsd  %xmm14, %xmm0, %xmm0  # alpha * B[i,j]

    # Add contributions from k < i: sum_{k=0}^{i-1} A[k][i] * B[k,j]
    testq   %r9, %r9
    je      .Lstore_row       # if i==0, no sum

    # Loop over k = 0..i-1
    xorq    %r11, %r11        # k = 0

.Linner_loop:
    cmpq    %r9, %r11         # if k >= i, done
    jge     .Lstore_row

    # Load A[k][i]: A is m x m, row-major: A[k,i] at k*m + i
    movq    %r11, %rax
    imulq   %r12, %rax        # k*m
    addq    %r9, %rax         # k*m + i
    vmovsd  (%r14,%rax,8), %xmm1   # A[k][i]

    # Load B[k,j]: B[k,j] at k*n + j
    movq    %r11, %rax
    imulq   %r13, %rax        # k*n
    addq    %r8, %rax         # k*n + j
    vmovsd  (%r15,%rax,8), %xmm2   # B[k,j]

    # Multiply and accumulate: xmm0 += A[k][i] * B[k,j]
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %r11
    jmp     .Linner_loop

.Lstore_row:
    # Store result: B[i,j] = alpha * original + sum contributions
    vmovsd  %xmm0, (%r10)

    incq    %r9
    jmp     .Lrow_loop

.Lnext_col:
    incq    %r8
    jmp     .Lcolumn_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmm, .-trmm
