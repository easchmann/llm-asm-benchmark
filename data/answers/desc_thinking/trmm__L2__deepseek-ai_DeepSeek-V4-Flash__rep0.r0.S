    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # We'll use:
    # r8  = m (rows/cols of A)
    # r9  = n (cols of B)
    # r10 = leading dimension of B = n
    # r11 = leading dimension of A = m
    # r12 = current row index i
    # r13 = current column index j in B
    # r14 = loop counter for k (column of A)
    # r15 = pointer to A row i
    # rax = row offset for A
    # rbx = pointer to B row i

    movq %rdi, %r8          # m
    movq %rsi, %r9          # n
    movq %r9, %r10          # leading dimension of B = n
    movq %r8, %r11          # leading dimension of A = m

    # Broadcast alpha to all lanes (if using SIMD)
    # Since alpha is in xmm0, we'll handle scalar ops mostly for correctness,
    # but we can use SIMD for the inner loop over n columns.

    # For each row i from 0 to m-1
    xorq %r12, %r12         # i = 0
.Lrow_loop:
    cmpq %r8, %r12
    jge .Ldone

    # Compute B[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B[k][j]
    # Since A is unit lower triangular, A[i][i]=1.
    # So for each i,j: B[i][j] = alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j])

    # First, scale B[i][*] by alpha and set it as the accumulator
    leaq (%r12,%r10,8), %rax   # rbx = &B[i][0]
    movq %rax, %rbx            # rbx = B[i][0]

    # Load n doubles from B[i] and multiply by alpha
    xorq %r13, %r13            # j = 0
.Lacc_init:
    cmpq %r9, %r13
    jge .Lk_loop_setup

    movsd (%rbx,%r13,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx,%r13,8)
    incq %r13
    jmp .Lacc_init

.Lk_loop_setup:
    # Now for k = i+1 .. m-1: add alpha * A[k][i] * B[k][j] to B[i][j]
    leaq 1(%r12), %r14         # k = i+1
.Lk_loop:
    cmpq %r8, %r14
    jge .Lnext_row

    # Compute pointer to A[k][i] : A + k*m + i
    movq %r14, %rax
    imulq %r11, %rax
    addq %r12, %rax
    leaq (%rdx,%rax,8), %r15   # r15 = &A[k][i]
    movsd (%r15), %xmm2        # a = A[k][i]
    mulsd %xmm0, %xmm2         # a = alpha * A[k][i]

    # Now for j = 0..n-1: B[i][j] += a * B[k][j]
    # B[k][0] = B + k*n
    movq %r14, %rax
    imulq %r10, %rax
    leaq (%rcx,%rax,8), %rax   # rax = &B[k][0]
    # B[i][0] is in rbx

    xorq %r13, %r13            # j = 0
.Lj_loop:
    cmpq %r9, %r13
    jge .Lk_done

    movsd (%rbx,%r13,8), %xmm3
    movsd (%rax,%r13,8), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm3
    movsd %xmm3, (%rbx,%r13,8)

    incq %r13
    jmp .Lj_loop

.Lk_done:
    incq %r14
    jmp .Lk_loop

.Lnext_row:
    incq %r12
    jmp .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
