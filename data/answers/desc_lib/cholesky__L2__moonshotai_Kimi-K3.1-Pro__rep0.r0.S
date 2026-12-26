    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    pushq   %rbx
    pushq   %r12
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %rbx              # rbx = address of row k
    movq    %rdi, %r15
    salq    $3, %r15                # r15 = row stride in bytes
    xorl    %r14d, %r14d            # r14 = k

    testq   %r12, %r12
    jle     .Lsuccess

.Lk_loop:
    # Compute the next diagonal pivot:
    #     s = A[k,k] - sum_{j<k} L[k,j]^2
    movsd   (%rbx,%r14,8), %xmm0
    xorl    %ecx, %ecx
    testq   %r14, %r14
    jz      .Lpivot_ready

.Lpivot_dot:
    movsd   (%rbx,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r14, %rcx
    jb      .Lpivot_dot

.Lpivot_ready:
    # Require s > 0.  This also rejects NaNs.
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfailure

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rbx,%r14,8)     # L[k,k] = sqrt(s)

    # For every row i below k, compute:
    # L[i,k] = (A[i,k] - sum_{j<k} L[i,j]*L[k,j]) / L[k,k]
    leaq    1(%r14), %r11            # r11 = i = k + 1
    cmpq    %r12, %r11
    jae     .Lnext_k
    leaq    (%rbx,%r15), %rdx        # rdx = address of row i

.Li_loop:
    movsd   (%rdx,%r14,8), %xmm2
    xorl    %ecx, %ecx
    testq   %r14, %r14
    jz      .Lcolumn_ready

.Lcolumn_dot:
    movsd   (%rdx,%rcx,8), %xmm3
    mulsd   (%rbx,%rcx,8), %xmm3
    subsd   %xmm3, %xmm2
    incq    %rcx
    cmpq    %r14, %rcx
    jb      .Lcolumn_dot

.Lcolumn_ready:
    divsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx,%r14,8)

    addq    %r15, %rdx               # advance to the next row
    incq    %r11
    cmpq    %r12, %r11
    jb      .Li_loop

.Lnext_k:
    incq    %r14
    addq    %r15, %rbx
    cmpq    %r12, %r14
    jb      .Lk_loop

.Lsuccess:
    xorl    %eax, %eax
    jmp     .Lepilogue

.Lfailure:
    leaq    1(%r14), %rax            # return k + 1

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r12
    popq    %rbx
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
