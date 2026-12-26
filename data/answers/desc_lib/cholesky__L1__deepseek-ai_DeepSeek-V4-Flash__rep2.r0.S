/* cholesky: long cholesky(long n, double *A)
   Computes in-place Cholesky decomposition of a symmetric positive-definite matrix.
   Returns 0 on success, or j+1 if the leading principal minor is not positive definite.
*/

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp            # align stack

    # Registers:
    # rdi = n, rsi = A
    movq  %rdi, %r15          # n
    movq  %rsi, %r14          # A

    # Loop over columns j = 0 .. n-1
    xorl  %r12d, %r12d        # j = 0
.Louter:
    cmpq  %r15, %r12
    jge   .Ldone_ok

    # Compute d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
    # We'll accumulate in xmm0 (double)
    xorpd  %xmm0, %xmm0      # sum = 0.0

    testq  %r12, %r12
    jz     .Lno_sum_diag

    # Row j, column pointer
    movq  %r14, %rax
    imulq %r15, %rax
    leaq  (%r14,%rax,8), %rbx   # &A[j][0]

    leaq  (%rbx,%r12,8), %rcx   # &A[j][j] (will be updated later)
    # Sum over k=0..j-1
    xorl  %r13d, %r13d        # k = 0
.Lsum_diag:
    movsd (%rbx,%r13,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    incq  %r13
    cmpq  %r12, %r13
    jl    .Lsum_diag

.Lno_sum_diag:
    # d = A[j][j] - sum
    movq  %r14, %rax
    imulq %r15, %rax
    leaq  (%r14,%rax,8), %rbx
    movsd (%rbx,%r12,8), %xmm1
    subsd %xmm0, %xmm1        # d in xmm1
    # Check d > 0
    xorpd %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jbe   .Lfail_j

    # A[j][j] = sqrt(d)
    sqrtsd %xmm1, %xmm1
    movq  %r14, %rax
    imulq %r15, %rax
    leaq  (%r14,%rax,8), %rbx
    movsd %xmm1, (%rbx,%r12,8)

    # Save sqrt(d) for later division (in xmm1)
    # We will need A[j][k] for i loop, so compute pointer to row j
    movq  %r14, %rax
    imulq %r15, %rax
    leaq  (%r14,%rax,8), %rbx   # &A[j][0]

    # Loop over i = j+1 .. n-1
    leaq  1(%r12), %r13        # i = j+1
.Linner:
    cmpq  %r15, %r13
    jge   .Lnext_j

    # Compute sum = sum_{k=0}^{j-1} A[i][k] * A[j][k]
    xorpd %xmm3, %xmm3        # sum = 0.0

    testq  %r12, %r12
    jz     .Lno_sum_inner

    # Row i pointer
    movq  %r14, %rax
    imulq %r15, %rax
    leaq  (%r14,%rax,8), %rcx   # &A[i][0]

    xorl  %r8d, %r8d          # k = 0
.Lsum_inner:
    movsd (%rcx,%r8,8), %xmm4
    mulsd (%rbx,%r8,8), %xmm4
    addsd %xmm4, %xmm3
    incq  %r8
    cmpq  %r12, %r8
    jl    .Lsum_inner

.Lno_sum_inner:
    # A[i][j] = (A[i][j] - sum) / A[j][j]
    movq  %r14, %rax
    imulq %r15, %rax
    leaq  (%r14,%rax,8), %rcx   # &A[i][0]
    movsd (%rcx,%r12,8), %xmm4  # A[i][j]
    subsd %xmm3, %xmm4
    divsd %xmm1, %xmm4          # divide by A[j][j]
    movsd %xmm4, (%rcx,%r12,8)

    incq  %r13
    jmp   .Linner

.Lnext_j:
    incq  %r12
    jmp   .Louter

.Lfail_j:
    leaq  1(%r12), %rax        # return j+1
    jmp   .Lend

.Ldone_ok:
    xorl  %eax, %eax

.Lend:
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

    .size cholesky, .-cholesky
