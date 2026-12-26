    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
#   rdi = n
#   rsi = A
#
# Register usage:
#   r8  = j
#   r9  = address of row j
#   r10 = k
#   r11 = i
#   rax = temporary row-i address, then return value
#   xmm0 = diagonal value, later A[j][j] = sqrt(d)
#   xmm1 = comparison zero or current A[i][j] value
#   xmm2 = multiplication temporary

cholesky:
    xorl    %r8d, %r8d                  # j = 0

.Lcolumn_loop:
    # r9 = A + j*n (in doubles), the start of row j.
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r9

    # d = A[j][j]
    movsd   (%r9,%r8,8), %xmm0

    # for (k = 0; k < j; ++k)
    #     d -= A[j][k] * A[j][k]
    xorl    %r10d, %r10d
.Ldiagonal_sum:
    cmpq    %r8, %r10
    jae     .Ldiagonal_sum_done
    movsd   (%r9,%r10,8), %xmm2
    mulsd   %xmm2, %xmm2
    subsd   %xmm2, %xmm0
    incq    %r10
    jmp     .Ldiagonal_sum

.Ldiagonal_sum_done:
    # Proceed only when d > 0.  UCOMISD makes ZF=CF=1 for NaN,
    # so JBE also rejects unordered results, as required by !(d > 0).
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe     .Lfailure

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r8,8)          # A[j][j] = sqrt(d)

    leaq    1(%r8), %r11                # i = j + 1

.Lrow_loop:
    cmpq    %rdi, %r11
    jae     .Lnext_column

    # rax = A + i*n, the start of row i.
    movq    %r11, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %rax

    # xmm1 = A[i][j]
    movsd   (%rax,%r8,8), %xmm1

    # for (k = 0; k < j; ++k)
    #     value -= A[i][k] * A[j][k]
    xorl    %r10d, %r10d
.Linner_sum:
    cmpq    %r8, %r10
    jae     .Linner_sum_done
    movsd   (%rax,%r10,8), %xmm2
    mulsd   (%r9,%r10,8), %xmm2
    subsd   %xmm2, %xmm1
    incq    %r10
    jmp     .Linner_sum

.Linner_sum_done:
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax,%r8,8)         # A[i][j] = value / A[j][j]

    incq    %r11
    jmp     .Lrow_loop

.Lnext_column:
    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lcolumn_loop

    xorl    %eax, %eax                  # success: return 0
    ret

.Lfailure:
    leaq    1(%r8), %rax                # return j + 1
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
