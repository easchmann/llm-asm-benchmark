.globl trmm

.text

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12          # r12 = m
    movq %rsi, %r13          # r13 = n
    movsd %xmm0, %xmm8       # xmm8 = alpha
    movq %rdx, %r14          # r14 = A
    movq %rcx, %r15          # r15 = B

    # We compute B = alpha * A^T * B
    # For each column j of B (j = 0..n-1):
    #   For each row i of result (i = 0..m-1):
    #     B[i][j] = alpha * sum_{k=0}^{i} A[k][i] * B[k][j]
    #     But A is unit lower triangular, and we only use A[k][i] for k < i (since diag=1)
    #     So B[i][j] = alpha * (B[i][j] + sum_{k=0}^{i-1} A[k][i] * B[k][j])
    # We'll update in place.

    movq %r12, %r8           # r8 = m (row index)
    xorq %rcx, %rcx          # column counter c = 0

.Lcol_loop:
    cmpq %r13, %rcx
    jge .Ldone

    # Process column c of B
    # We need to compute for each row i:
    #   B[i][c] = alpha * (B[i][c] + sum_{k<i} A[k][i] * B[k][c])
    # We'll do this by iterating i from 0 to m-1, updating B[i][c] in place.

    xorq %r9, %r9            # i = 0

.Lrow_loop:
    cmpq %r12, %r9
    jge .Lnext_col

    # Compute sum = B[i][c]
    movq %r9, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r15,%rax,8), %xmm0   # xmm0 = B[i][c]

    # Now add contributions from k < i
    xorq %r10, %r10          # k = 0

.Lk_loop:
    cmpq %r9, %r10
    jge .Lapply_alpha

    # A[k][i]: A row k, column i -> index k*m + i
    movq %r10, %rax
    imulq %r12, %rax
    addq %r9, %rax
    movsd (%r14,%rax,8), %xmm1   # xmm1 = A[k][i]

    # B[k][c]: B row k, column c -> index k*n + c
    movq %r10, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r15,%rax,8), %xmm2   # xmm2 = B[k][c]

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0           # sum += A[k][i] * B[k][c]

    incq %r10
    jmp .Lk_loop

.Lapply_alpha:
    mulsd %xmm8, %xmm0           # sum *= alpha
    movq %r9, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd %xmm0, (%r15,%rax,8)   # store back to B[i][c]

    incq %r9
    jmp .Lrow_loop

.Lnext_col:
    incq %rcx
    jmp .Lcol_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
