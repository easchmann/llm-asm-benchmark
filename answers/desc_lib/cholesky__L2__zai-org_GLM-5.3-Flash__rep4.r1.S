# long cholesky(long n, double *A)
# rdi = n, rsi = A (row-major n x n)
# Computes lower-triangular Cholesky factor in place (lower triangle only).
# Returns 0 on success, or k+1 for the smallest k whose leading (k+1)x(k+1)
# leading submatrix is not positive definite.

    .text
    .globl  cholesky
    .type   cholesky, @function
    .p2align 4
cholesky:
    xor     %r8d, %r8d              # j = 0 (column index)
    xorps   %xmm3, %xmm3            # 0.0
.Ljloop:                            # ---- for j = 0 .. n-1 ----
    mov     %r8, %rax
    imul    %rdi, %rax              # rax = j*n
    lea     (%rsi,%rax,8), %r11     # r11 = &A[j*n] (row j base)

    # s = A[j][j] - sum_{k=0}^{j-1} L[j][k]^2
    movsd   (%r11,%r8,8), %xmm0     # s = A[j][j]
    xor     %r10d, %r10d            # k = 0
    cmp     %r8, %r10
    jae     .Lkdone
    mov     %r11, %rcx              # walk row j from k = 0
.Lk:
    movsd   (%rcx), %xmm1           # L[j][k]
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0            # s -= L[j][k]^2
    add     $8, %rcx
    inc     %r10
    cmp     %r8, %r10
    jb      .Lk
.Lkdone:
    # pivot must be strictly positive (NaN also fails)
    comisd  %xmm3, %xmm0            # compare s with 0.0
    ja      .Lok                    # taken iff s > 0 (ordered)
    lea     1(%r8), %rax            # return j + 1
    ret
.Lok:
    sqrtsd  %xmm0, %xmm2            # L[j][j] = sqrt(s)
    movsd   %xmm2, (%r11,%r8,8)

    # ---- for i = j+1 .. n-1 ----
    lea     1(%r8), %r9
    cmp     %rdi, %r9
    jae     .Ljnext
.Liloop:
    mov     %r9, %rax
    imul    %rdi, %rax              # rax = i*n
    lea     (%rsi,%rax,8), %rdx     # rdx = &A[i*n] (row i base)
    # s = A[i][j] - sum_{k=0}^{j-1} L[i][k]*L[j][k]
    movsd   (%rdx,%r8,8), %xmm0     # s = A[i][j]
    xor     %r10d, %r10d            # k = 0
    cmp     %r8, %r10
    jae     .Likdone
.Lik:
    movsd   (%r11,%r10,8), %xmm1    # L[j][k]
    movsd   (%rdx,%r10,8), %xmm4    # A[i][k] (already L[i][k])
    mulsd   %xmm1, %xmm4
    subsd   %xmm4, %xmm0            # s -= L[i][k]*L[j][k]
    inc     %r10
    cmp     %r8, %r10
    jb      .Lik
.Likdone:
    divsd   %xmm2, %xmm0            # L[i][j] = s / L[j][j]
    movsd   %xmm0, (%rdx,%r8,8)     # store into lower triangle

    inc     %r9
    cmp     %rdi, %r9
    jb      .Liloop
.Ljnext:
    inc     %r8
    cmp     %rdi, %r8
    jb      .Ljloop

    xor     %eax, %eax              # return 0
    ret
    .size   cholesky, .-cholesky
