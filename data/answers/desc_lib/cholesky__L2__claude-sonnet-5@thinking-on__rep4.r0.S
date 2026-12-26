# long cholesky(long n, double *A)
#
# A is an n x n matrix stored row-major (double entries).
# Computes in-place Cholesky factorization A = L * L^T,
# where L is lower triangular with positive diagonal,
# writing L into the lower triangle (including diagonal) of A.
# Upper triangle of A is left unchanged.
#
# Returns 0 on success.
# If the leading (k+1)x(k+1) submatrix is not positive definite
# (for the smallest such k), returns k+1 and A may be partly
# overwritten.
#
# Register usage:
#   rdi = n
#   rsi = A
#   rbx = row stride in bytes (n*8)   [callee-saved, preserved]
#   r12 = pointer to row k (&A[k*n])  [callee-saved, preserved]
#   r13 = pointer to row j (&A[j*n])  [callee-saved, preserved]
#   r8  = k
#   r9  = j
#   r10 = p

    .globl cholesky
cholesky:
    push %rbx
    push %r12
    push %r13

    leaq (,%rdi,8), %rbx          # rbx = n*8 (bytes per row)

    xorq %r8, %r8                 # k = 0

.Louter:
    cmpq %rdi, %r8
    jge  .Lsuccess

    # r12 = &A[k*n]
    movq %r8, %r12
    imulq %rbx, %r12
    addq %rsi, %r12

    xorq %r9, %r9                 # j = 0

.Lj_loop:
    cmpq %r8, %r9
    jge  .Lj_done

    movsd (%r12,%r9,8), %xmm0     # sum = A[k][j]

    # r13 = &A[j*n]
    movq %r9, %r13
    imulq %rbx, %r13
    addq %rsi, %r13

    xorq %r10, %r10               # p = 0
.Lp_loop:
    cmpq %r9, %r10
    jge  .Lp_done
    movsd (%r12,%r10,8), %xmm1    # A[k][p]
    mulsd (%r13,%r10,8), %xmm1    # * A[j][p]
    subsd %xmm1, %xmm0
    incq %r10
    jmp  .Lp_loop
.Lp_done:

    divsd (%r13,%r9,8), %xmm0     # sum /= A[j][j]
    movsd %xmm0, (%r12,%r9,8)     # A[k][j] = sum

    incq %r9
    jmp  .Lj_loop

.Lj_done:
    movsd (%r12,%r8,8), %xmm0     # sum = A[k][k]

    xorq %r10, %r10               # p = 0
.Ldiag_loop:
    cmpq %r8, %r10
    jge  .Ldiag_done
    movsd (%r12,%r10,8), %xmm1    # A[k][p]
    mulsd %xmm1, %xmm1            # A[k][p]^2
    subsd %xmm1, %xmm0
    incq %r10
    jmp  .Ldiag_loop
.Ldiag_done:

    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0           # compare sum with 0.0
    jbe  .Lfail                   # sum <= 0 (or NaN) -> not positive definite

    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%r12,%r8,8)     # A[k][k] = sqrt(sum)

    incq %r8
    jmp  .Louter

.Lfail:
    movq %r8, %rax
    incq %rax
    jmp  .Lepilogue

.Lsuccess:
    xorq %rax, %rax

.Lepilogue:
    pop %r13
    pop %r12
    pop %rbx
    ret
