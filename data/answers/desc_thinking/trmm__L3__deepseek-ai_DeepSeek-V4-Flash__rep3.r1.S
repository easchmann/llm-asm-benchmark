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
    #     B[i][j] = alpha * (B[i][j] + sum_{k>i} A[k][i] * B[k][j])
    # Since A is lower triangular, A[k][i] for k > i is the part below diagonal.

    movq %r12, %r8           # r8 = m (not used directly, but keep for clarity)
    xorq %rcx, %rcx          # column counter c = 0

.Lcol_loop:
    cmpq %r13, %rcx
    jge .Ldone

    # Process column c of B
    # We'll iterate i from 0 to m-1, but compute sum from k=i..m-1
    xorq %r9, %r9            # i = 0

.Lrow_loop:
    cmpq %r12, %r9
    jge .Lnext_col

    # Compute sum = alpha * B[i][c]
    movq %r9, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    movsd (%r15,%rax,8), %xmm0   # xmm0 = B[i][c]
    mulsd %xmm8, %xmm0           # xmm0 = alpha * B[i][c]

    # Now add contributions from k > i
    movq %r9, %r10
    incq %r10                    # k = i + 1

.Lk_loop:
    cmpq %r12, %r10
    jge .Lstore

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

    mulsd %xmm8, %xmm1           # alpha * A[k][i]
    mulsd %xmm2, %xmm1           # alpha * A[k][i] * B[k][c]
    addsd %xmm1, %xmm0           # sum += alpha * A[k][i] * B[k][c]

    incq %r10
    jmp .Lk_loop

.Lstore:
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
