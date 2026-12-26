# long cholesky(long n, double *A)
#   rdi = n (n >= 1), rsi = A (n x n double, row-major)
# In-place Cholesky factorization (lower triangle, including diagonal).
# Returns j+1 on failure at column j, 0 on success.
#
# Register usage (all caller-saved, no stack frame needed):
#   rdi = n
#   rax = row stride in bytes (n * 8)
#   r8  = j (current column)
#   r9  = i (current row in inner loop)
#   rcx = k (dot-product index)
#   r10 = &A[j][0]
#   r11 = &A[i][0]
#   xmm0 = d / A[j][j] = sqrt(d)
#   xmm1, xmm2 = temporaries
#   xmm3 = running sum
#
# The loops follow the naive C order exactly (sequential adds/muls,
# no FMA) so results are bit-identical to the straightforward
# reference implementation.

    .text
    .globl cholesky
    .type  cholesky, @function
cholesky:
    mov   rax, rdi            # rax = n
    shl   rax, 3              # rax = n * 8 (row stride in bytes)
    mov   r10, rsi            # r10 = &A[j][0], j = 0 initially
    xor   r8d, r8d            # j = 0

.Louter:
    # ---- d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2 ----
    movsd xmm0, [r10 + r8*8]  # d = A[j][j]
    xor   ecx, ecx            # k = 0
    test  r8, r8
    je    .Ldiag
.Ldsum:
    movsd xmm1, [r10 + rcx*8] # A[j][k]
    mulsd xmm1, xmm1          # A[j][k]^2
    subsd xmm0, xmm1          # d -= ...
    inc   rcx
    cmp   rcx, r8
    jb    .Ldsum

.Ldiag:
    # ---- if (!(d > 0)) return j + 1 ----
    # (also correctly rejects NaN: comisd sets CF/ZF for unordered)
    xorps xmm2, xmm2
    comisd xmm0, xmm2
    ja    .Lok
    lea   rax, [r8 + 1]
    ret

.Lok:
    # ---- A[j][j] = sqrt(d) ----
    sqrtsd xmm0, xmm0
    movsd  [r10 + r8*8], xmm0

    # ---- update column j in rows i = j+1 .. n-1 ----
    lea   r9, [r8 + 1]        # i = j + 1
    cmp   r9, rdi
    jae   .Lnext              # no rows below -> next column
    lea   r11, [r10 + rax]    # r11 = &A[i][0]

.Linner:
    # s = sum_{k=0}^{j-1} A[i][k] * A[j][k]
    xor   ecx, ecx            # k = 0
    xorps xmm3, xmm3
    test  r8, r8
    je    .Lupd
.Lisum:
    movsd xmm1, [r11 + rcx*8] # A[i][k]
    movsd xmm2, [r10 + rcx*8] # A[j][k]
    mulsd xmm1, xmm2          # A[i][k] * A[j][k]
    addsd xmm3, xmm1          # s += ...
    inc   rcx
    cmp   rcx, r8
    jb    .Lisum

.Lupd:
    # A[i][j] = (A[i][j] - s) / A[j][j]
    movsd xmm1, [r11 + r8*8]  # A[i][j]
    subsd xmm1, xmm3          # - s
    divsd xmm1, xmm0          # / A[j][j]
    movsd [r11 + r8*8], xmm1  # store (only accessed when i >= j)

    add   r11, rax            # next row
    inc   r9
    cmp   r9, rdi
    jb    .Linner

.Lnext:
    add   r10, rax            # r10 = &A[j+1][0]
    inc   r8                  # j++
    cmp   r8, rdi
    jb    .Louter

    xor   eax, eax            # return 0
    ret
