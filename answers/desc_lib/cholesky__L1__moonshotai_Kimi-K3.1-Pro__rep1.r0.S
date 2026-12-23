.text
.globl cholesky
.type cholesky, @function

cholesky:
    # rdi = n, rsi = A
    xorl    %r8d, %r8d              # j = 0
    movq    %rsi, %r9               # r9 = &A[j][0]
    movq    %rdi, %r11
    salq    $3, %r11                # r11 = row stride in bytes (8*n)

.Lcolumn:
    # d = A[j][j]
    movsd   (%r9,%r8,8), %xmm0

    # d -= A[j][k] * A[j][k], for k = 0 .. j-1
    xorl    %ecx, %ecx              # k = 0
.Ldiag_sum:
    cmpq    %r8, %rcx
    jge     .Ldiag_sum_done
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Ldiag_sum

.Ldiag_sum_done:
    # Continue only if d > 0.  This also rejects NaN.
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0            # compare d with 0.0
    jbe     .Lnot_positive

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r8,8)      # A[j][j] = sqrt(d)

    # for (i = j+1; i < n; ++i)
    leaq    1(%r8), %r10            # i = j + 1
    cmpq    %rdi, %r10
    jge     .Lnext_column
    leaq    (%r9,%r11), %rdx        # rdx = &A[i][0]

.Lrow:
    # xmm2 = A[i][j]
    movsd   (%rdx,%r8,8), %xmm2

    # xmm2 -= A[i][k] * A[j][k], for k = 0 .. j-1
    xorl    %ecx, %ecx              # k = 0
.Lrow_sum:
    cmpq    %r8, %rcx
    jge     .Lrow_sum_done
    movsd   (%rdx,%rcx,8), %xmm3
    mulsd   (%r9,%rcx,8), %xmm3
    subsd   %xmm3, %xmm2
    incq    %rcx
    jmp     .Lrow_sum

.Lrow_sum_done:
    divsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx,%r8,8)     # A[i][j] = result / A[j][j]

    addq    %r11, %rdx              # advance to the next row
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

.Lnext_column:
    addq    %r11, %r9               # advance row-j pointer
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lcolumn

    xorl    %eax, %eax              # success: return 0
    ret

.Lnot_positive:
    leaq    1(%r8), %rax            # failure: return j + 1
    ret

.size cholesky, .-cholesky
.section .note.GNU-stack,"",@progbits
