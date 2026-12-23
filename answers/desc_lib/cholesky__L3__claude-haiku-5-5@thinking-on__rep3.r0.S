# long cholesky(long n, double *A)
# System V AMD64: n in %rdi, A in %rsi, return value in %rax.
#
# Row-major in-place Cholesky (Cholesky-Banachiewicz order). Only the lower
# triangle of A is read, and it is overwritten with L. The upper triangle is
# never touched.
#
# Returns 0 on success. If the leading (j+1)x(j+1) block is not positive
# definite, returns j+1 for the first such j. A may be partly overwritten.
#
# Uses only caller-saved registers, so no stack frame is needed and no calls
# are made. Scalar SSE2 only.

    .text
    .globl  cholesky
    .type   cholesky, @function

cholesky:
    xorl    %r8d, %r8d                  # j = 0

.Ljloop:
    cmpq    %rdi, %r8                   # if j >= n: success
    jge     .Lsuccess

    movq    %r8, %rax
    imulq   %rdi, %rax                  # rax = j*n
    leaq    (%rsi,%rax,8), %rdx         # rdx = &A[j][0]

    leaq    (%rdx,%r8,8), %rcx          # rcx = &A[j][j]
    movsd   (%rcx), %xmm0               # xmm0 = s = A[j][j]

    # s -= sum_{k<j} L[j][k]^2
    xorl    %r10d, %r10d                # k = 0
.Lkloop1:
    cmpq    %r8, %r10
    jge     .Lkdone1
    movsd   (%rdx,%r10,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0                # xmm0 = xmm0 - xmm1
    incq    %r10
    jmp     .Lkloop1
.Lkdone1:

    # Positive-definiteness test: fails if s <= 0 or s is NaN.
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0                # flags from s vs 0; NaN gives unordered
    ja      .Lpos
    leaq    1(%r8), %rax                # return j+1
    ret

.Lpos:
    sqrtsd  %xmm0, %xmm0                # xmm0 = L[j][j]
    movsd   %xmm0, (%rcx)               # store L[j][j]

    # For i = j+1 .. n-1: L[i][j] = (A[i][j] - sum_{k<j} L[i][k]*L[j][k]) / L[j][j]
    leaq    1(%r8), %r9                 # i = j+1
.Liloop:
    cmpq    %rdi, %r9
    jge     .Ljnext

    movq    %r9, %rcx
    imulq   %rdi, %rcx                  # rcx = i*n
    leaq    (%rsi,%rcx,8), %r11         # r11 = &A[i][0]

    movsd   (%r11,%r8,8), %xmm1         # xmm1 = A[i][j]
    xorl    %r10d, %r10d                # k = 0
.Lkloop2:
    cmpq    %r8, %r10
    jge     .Lkdone2
    movsd   (%r11,%r10,8), %xmm2        # L[i][k]
    mulsd   (%rdx,%r10,8), %xmm2        # * L[j][k]
    subsd   %xmm2, %xmm1                # xmm1 -= product
    incq    %r10
    jmp     .Lkloop2
.Lkdone2:

    divsd   %xmm0, %xmm1                # xmm1 = xmm1 / L[j][j]
    movsd   %xmm1, (%r11,%r8,8)         # store L[i][j]

    incq    %r9
    jmp     .Liloop

.Ljnext:
    incq    %r8
    jmp     .Ljloop

.Lsuccess:
    xorl    %eax, %eax                  # return 0
    ret

    .size   cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
