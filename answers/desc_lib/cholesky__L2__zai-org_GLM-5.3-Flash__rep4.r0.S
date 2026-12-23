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
    xor     r8d, r8d                # j = 0 (column index)
    xorps   xmm3, xmm3              # 0.0
.Ljloop:                            # ---- for j = 0 .. n-1 ----
    mov     rax, r8
    imul    rax, rdi                # rax = j*n
    lea     r11, [rsi + rax*8]      # r11 = &A[j*n] (row j)

    # s = A[j][j] - sum_{k=0}^{j-1} L[j][k]^2
    movsd   xmm0, [r11 + r8*8]      # s = A[j][j]
    xor     r10d, r10d              # k = 0
    cmp     r10, r8
    jae     .Lkdone
    mov     rcx, r11                # walk row j from k = 0
.Lk:
    movsd   xmm1, [rcx]             # L[j][k]
    mulsd   xmm1, xmm1
    subsd   xmm0, xmm1              # s -= L[j][k]^2
    add     rcx, 8
    inc     r10
    cmp     r10, r8
    jb      .Lk
.Lkdone:
    # pivot must be strictly positive (NaN also fails)
    comisd  xmm0, xmm3
    ja      .Lok
    lea     rax, [r8 + 1]           # return j + 1
    ret
.Lok:
    sqrtsd  xmm2, xmm0              # L[j][j] = sqrt(s)
    movsd   [r11 + r8*8], xmm2

    # ---- for i = j+1 .. n-1 ----
    lea     r9, [r8 + 1]
    cmp     r9, rdi
    jae     .Ljnext
.Liloop:
    mov     rax, r9
    imul    rax, rdi                # rax = i*n
    lea     rax, [rsi + rax*8]      # rax = &A[i*n] (row i base)
    # s = A[i][j] - sum_{k=0}^{j-1} L[i][k]*L[j][k]
    movsd   xmm0, [rax + r8*8]      # s = A[i][j]
    mov     rcx, r11                # walk row j (L[j][k])
    mov     rdx, rax                # walk row i (old A[i][k])
    xor     r10d, r10d              # k = 0
    cmp     r10, r8
    jae     .Likdone
.Lik:
    movsd   xmm1, [rcx]             # L[j][k]
    movsd   xmm4, [rdx]             # A[i][k] (already L[i][k])
    mulsd   xmm4, xmm1
    subsd   xmm0, xmm4              # s -= L[i][k]*L[j][k]
    add     rcx, 8
    add     rdx, 8
    inc     r10
    cmp     r10, r8
    jb      .Lik
.Likdone:
    divsd   xmm0, xmm2              # L[i][j] = s / L[j][j]
    movsd   [rax + r8*8], xmm0      # store into lower triangle

    inc     r9
    cmp     r9, rdi
    jb      .Liloop
.Ljnext:
    inc     r8
    cmp     r8, rdi
    jb      .Ljloop

    xor     eax, eax                # return 0
    ret
    .size   cholesky, .-cholesky
