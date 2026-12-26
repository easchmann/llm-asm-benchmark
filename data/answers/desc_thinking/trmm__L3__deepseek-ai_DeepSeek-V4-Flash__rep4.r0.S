    .text
    .globl trmm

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

    # We will compute C = alpha * A^T * B, where A is unit lower triangular (m x m), 
    # B is m x n (row-major). Output overwrites B.

    # Unless m is small, use a blocked algorithm. For simplicity,
    # handle the general case with nested loops.

    # For each j in 0..n-1, compute B[i][j] for all i.

    # We'll iterate j outer, then i outer, then k inner.
    # For a given (i, j):
    #   sum = 0
    #   For k = 0..i:
    #      sum += A[k][i] * B[k][j]   ( because A^T[i][k] = A[k][i] )
    #   B[i][j] = alpha * sum

    # Since A is unit lower triangular, A[k][i] = 0 if k > i.
    # Also A[i][i] = 1 (unit diagonal).
    # So sum = B[i][j] + sum_{k<i} A[k][i]*B[k][j].

    # We'll loop i from 0 to m-1, j from 0 to n-1, and for each i, 
    # we compute a running dot product using the previously computed B[0..i-1][j].

    movq %rdi, %r12          # r12 = m
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = A
    movq %rcx, %r15          # r15 = B

    # We'll use a straightforward approach: for each i,j, 
    # sum = B[i][j] (since A[i][i]=1) plus contributions from k<i.

    movq $0, %r8             # i = 0
.Louter_i:
    cmpq %r12, %r8
    jge .Ldone

    # For this i, loop over j
    movq $0, %r9             # j = 0
.Louter_j:
    cmpq %r13, %r9
    jge .Lnext_i

    # Compute sum = B[i][j] * alpha? Wait, we compute alpha * sum later.
    # sum = B[i][j] initially (the diagonal term)
    leaq (%r15,%r8,%r13), %rax    # B + i*n
    movq %r9, %rbx                # j
    shlq $3, %rbx                 # j*8
    addq %rbx, %rax               # &B[i][j]
    movsd (%rax), %xmm1           # xmm1 = B[i][j]

    # Now add contributions from k=0..i-1: A[k][i]*B[k][j]
    movq $0, %r10                 # k = 0
.Linner_k:
    cmpq %r8, %r10
    jge .Ldone_k

    # A[k][i] : element at row k, col i in A -> index k*m + i
    leaq (%r14,%r10,%r12), %rax   # A + k*m
    movq %r8, %rbx                # i
    shlq $3, %rbx
    addq %rbx, %rax               # &A[k][i]
    movsd (%rax), %xmm2           # xmm2 = A[k][i]

    # B[k][j] : row k, col j -> B + k*n + j
    leaq (%r15,%r10,%r13), %rax   # B + k*n
    movq %r9, %rbx
    shlq $3, %rbx
    addq %rbx, %rax               # &B[k][j]
    movsd (%rax), %xmm3           # xmm3 = B[k][j]

    # sum += A[k][i] * B[k][j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    incq %r10
    jmp .Linner_k
.Ldone_k:

    # multiply by alpha
    mulsd %xmm0, %xmm1

    # store back
    leaq (%r15,%r8,%r13), %rax    # B + i*n
    movq %r9, %rbx
    shlq $3, %rbx
    addq %rbx, %rax
    movsd %xmm1, (%rax)

    incq %r9
    jmp .Louter_j
.Lnext_i:
    incq %r8
    jmp .Louter_i

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
