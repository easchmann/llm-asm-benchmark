    .text
    .p2align 4
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
#   rdi = n
#   rsi = A
#
# Column-oriented Cholesky factorisation.  All sums are evaluated in
# increasing column order, and only entries in the lower triangle are read.

cholesky:
    xorl    %r8d, %r8d              # r8 = k = 0

.Louter_loop:
    cmpq    %rdi, %r8
    jae     .Lsuccess

    # rdx = &A[k*n], the beginning of row k.
    movq    %r8, %rdx
    imulq   %rdi, %rdx
    leaq    (%rsi,%rdx,8), %rdx

    # Compute A[k,k] - sum_{m=0}^{k-1} L[k,m]^2.
    movsd   (%rdx,%r8,8), %xmm0
    xorl    %r9d, %r9d              # r9 = m = 0

.Ldiagonal_sum:
    cmpq    %r8, %r9
    jae     .Ldiagonal_ready

    movsd   (%rdx,%r9,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %r9
    jmp     .Ldiagonal_sum

.Ldiagonal_ready:
    # Require the diagonal residual to be strictly positive.  The jump
    # also handles an unordered (NaN) comparison as a failure.
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe     .Lfailure

    sqrtsd  %xmm0, %xmm1            # xmm1 = L[k,k]
    movsd   %xmm1, (%rdx,%r8,8)

    # Compute the entries below the diagonal in column k.
    leaq    1(%r8), %r9             # r9 = i = k + 1

.Lcolumn_loop:
    cmpq    %rdi, %r9
    jae     .Lnext_k

    # rcx = &A[i*n], the beginning of row i.
    movq    %r9, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %rcx

    # xmm0 = A[i,k] - sum_{m=0}^{k-1} L[i,m] * L[k,m].
    movsd   (%rcx,%r8,8), %xmm0
    xorl    %r10d, %r10d            # r10 = m = 0

.Ldot_product:
    cmpq    %r8, %r10
    jae     .Ldot_product_ready

    movsd   (%rcx,%r10,8), %xmm2
    mulsd   (%rdx,%r10,8), %xmm2
    subsd   %xmm2, %xmm0
    incq    %r10
    jmp     .Ldot_product

.Ldot_product_ready:
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rcx,%r8,8)     # A[i,k] = L[i,k]

    incq    %r9
    jmp     .Lcolumn_loop

.Lnext_k:
    incq    %r8
    jmp     .Louter_loop

.Lfailure:
    leaq    1(%r8), %rax            # return k + 1
    ret

.Lsuccess:
    xorl    %eax, %eax              # return 0
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
