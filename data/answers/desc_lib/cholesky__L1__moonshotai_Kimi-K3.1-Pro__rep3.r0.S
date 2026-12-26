    .text
    .globl cholesky
    .type cholesky, @function

# long cholesky(long n, double *A)
#
# Register usage:
#   rdi  = n
#   rsi  = A
#   rcx  = current column j
#   r10  = row stride in bytes (n * 8)
#   r11  = address of row j
#   r8   = address of current row i
#   rdx  = current row index i
#   rax  = inner index k / return value
#   xmm3 = A[j][j] after taking its square root

cholesky:
    testq   %rdi, %rdi
    jle     .Lsuccess

    movq    %rsi, %r11
    movq    %rdi, %r10
    shlq    $3, %r10
    xorl    %ecx, %ecx

.Lcolumn_loop:
    # d = A[j][j]
    movsd   (%r11,%rcx,8), %xmm0

    # sum = sum_{k=0}^{j-1} A[j][k]^2
    xorpd   %xmm1, %xmm1
    xorl    %eax, %eax
    testq   %rcx, %rcx
    je      .Ldiagonal_sum_done

.Ldiagonal_sum_loop:
    movsd   (%r11,%rax,8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Ldiagonal_sum_loop

.Ldiagonal_sum_done:
    subsd   %xmm1, %xmm0

    # Continue only when d > 0.  This also rejects NaN and negative zero.
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    jbe     .Lnot_positive

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r11,%rcx,8)
    movapd  %xmm0, %xmm3

    # for (i = j + 1; i < n; ++i)
    leaq    1(%rcx), %rdx
    cmpq    %rdi, %rdx
    jae     .Lnext_column

    movq    %r11, %r8
    addq    %r10, %r8

.Lrow_loop:
    # value = A[i][j]
    movsd   (%r8,%rcx,8), %xmm0

    # sum = sum_{k=0}^{j-1} A[i][k] * A[j][k]
    xorpd   %xmm1, %xmm1
    xorl    %eax, %eax
    testq   %rcx, %rcx
    je      .Ldot_sum_done

.Ldot_sum_loop:
    movsd   (%r8,%rax,8), %xmm2
    mulsd   (%r11,%rax,8), %xmm2
    addsd   %xmm2, %xmm1
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Ldot_sum_loop

.Ldot_sum_done:
    subsd   %xmm1, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, (%r8,%rcx,8)

    incq    %rdx
    addq    %r10, %r8
    cmpq    %rdi, %rdx
    jb      .Lrow_loop

.Lnext_column:
    incq    %rcx
    addq    %r10, %r11
    cmpq    %rdi, %rcx
    jb      .Lcolumn_loop

.Lsuccess:
    xorl    %eax, %eax
    ret

.Lnot_positive:
    leaq    1(%rcx), %rax
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
