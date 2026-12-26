    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    # r8 = i
    xorl    %r8d, %r8d

.Lrow_loop:
    # rdx = &A[i*n], the start of row i
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %rdx

    # r9 = j; process columns 0 through i
    xorl    %r9d, %r9d

.Lcolumn_loop:
    # r11 = &A[j*n], the start of row j
    movq    %r9, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r11

    # xmm0 = A[i,j] - sum_{k=0}^{j-1} L[i,k]*L[j,k]
    movsd   (%rdx,%r9,8), %xmm0
    xorl    %r10d, %r10d
    testq   %r9, %r9
    je      .Lsum_done

.Lsum_loop:
    movsd   (%rdx,%r10,8), %xmm1
    mulsd   (%r11,%r10,8), %xmm1
    subsd   %xmm1, %xmm0
    incq    %r10
    cmpq    %r9, %r10
    jb      .Lsum_loop

.Lsum_done:
    cmpq    %r8, %r9
    jne     .Loff_diagonal

    # Diagonal pivot: require it to be strictly positive.  The unordered
    # case (NaN) is also treated as failure.
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lnot_positive_definite

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rdx,%r9,8)
    jmp     .Lnext_column

.Loff_diagonal:
    # L[i,j] = (A[i,j] - dot product) / L[j,j]
    divsd   (%r11,%r9,8), %xmm0
    movsd   %xmm0, (%rdx,%r9,8)

.Lnext_column:
    incq    %r9
    cmpq    %r8, %r9
    jbe     .Lcolumn_loop

    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lrow_loop

    xorl    %eax, %eax
    ret

.Lnot_positive_definite:
    # The failing leading principal block has size i+1.
    leaq    1(%r8), %rax
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
