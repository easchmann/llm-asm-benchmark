    .text
    .globl  cholesky
    .type   cholesky, @function
# long cholesky(long n, double *A)
#   rdi = n, rsi = A
# Registers:
#   rcx = n*8 (row stride in bytes)
#   r8  = j
#   rdx = &A[j][0]
#   r9  = i
#   r10 = &A[i][0]
#   rax = k
#   xmm2 = A[j][j] after the sqrt
cholesky:
    leaq    (,%rdi,8), %rcx
    xorq    %r8, %r8
    movq    %rsi, %rdx

.Lcol:
    cmpq    %rdi, %r8
    jge     .Lok

    # s = sum_{k<j} A[j][k]^2
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Ls1:
    cmpq    %r8, %rax
    jge     .Ls1e
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Ls1
.Ls1e:
    movsd   (%rdx,%r8,8), %xmm2
    subsd   %xmm0, %xmm2            # d = A[j][j] - s
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    ja      .Lpos                   # d > 0 (false for NaN)
    leaq    1(%r8), %rax
    ret
.Lpos:
    sqrtsd  %xmm2, %xmm2
    movsd   %xmm2, (%rdx,%r8,8)

    # rows i = j+1 .. n-1
    leaq    1(%r8), %r9
    leaq    (%rdx,%rcx), %r10
.Lrow:
    cmpq    %rdi, %r9
    jge     .Lrowend
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax
.Ls2:
    cmpq    %r8, %rax
    jge     .Ls2e
    movsd   (%r10,%rax,8), %xmm1
    mulsd   (%rdx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    jmp     .Ls2
.Ls2e:
    movsd   (%r10,%r8,8), %xmm1
    subsd   %xmm0, %xmm1
    divsd   %xmm2, %xmm1
    movsd   %xmm1, (%r10,%r8,8)
    incq    %r9
    addq    %rcx, %r10
    jmp     .Lrow

.Lrowend:
    incq    %r8
    addq    %rcx, %rdx
    jmp     .Lcol

.Lok:
    xorl    %eax, %eax
    ret
    .size   cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
