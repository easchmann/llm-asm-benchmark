# long cholesky(long n, double *A)
#
# System V AMD64 calling convention:
#   rdi = n
#   rsi = A  (pointer to n x n matrix, row-major)
#
# Standard Cholesky-Banachiewicz algorithm, reading only the lower
# triangle (including the diagonal) of A and overwriting it with L.
#
# Register usage:
#   rdi = n                (unchanged)
#   rsi = A                (unchanged)
#   rcx = i                (outer loop, row index)
#   rdx = j                (inner loop, column index, 0..i)
#   r8  = k                (innermost loop, 0..j-1)
#   r9  = i*n   (baseI)
#   r10 = j*n   (baseJ)
#   r11 = scratch index
#   rax = scratch
#   xmm0 = running sum
#   xmm1, xmm2, xmm3 = scratch

    .text
    .globl cholesky
    .type cholesky, @function
cholesky:
    xor     %rcx, %rcx            # i = 0
.Louter:
    cmp     %rdi, %rcx            # compare i (rcx) with n (rdi)
    jge     .Lsuccess             # if i >= n, done

    mov     %rcx, %rax
    imul    %rdi, %rax            # rax = i*n
    mov     %rax, %r9             # r9 = baseI = i*n

    xor     %rdx, %rdx            # j = 0
.Linner_j:
    cmp     %rcx, %rdx            # compare j (rdx) with i (rcx)
    jg      .Lend_j               # if j > i, end inner loop

    mov     %rdx, %rax
    imul    %rdi, %rax            # rax = j*n
    mov     %rax, %r10            # r10 = baseJ = j*n

    lea     (%r9,%rdx), %r11      # idx = baseI + j
    movsd   (%rsi,%r11,8), %xmm0  # sum = A[i][j]

    xor     %r8, %r8              # k = 0
.Lk_loop:
    cmp     %rdx, %r8             # compare k (r8) with j (rdx)
    jge     .Lk_end               # if k >= j, end k loop

    lea     (%r9,%r8), %r11       # idx = baseI + k
    movsd   (%rsi,%r11,8), %xmm1  # xmm1 = A[i][k]
    lea     (%r10,%r8), %r11      # idx = baseJ + k
    movsd   (%rsi,%r11,8), %xmm2  # xmm2 = A[j][k]
    mulsd   %xmm2, %xmm1          # xmm1 = A[i][k]*A[j][k]
    subsd   %xmm1, %xmm0          # sum -= xmm1

    inc     %r8
    jmp     .Lk_loop
.Lk_end:

    cmp     %rcx, %rdx            # compare j (rdx) with i (rcx)
    je      .Ldiag                # if j == i, diagonal case

    # off-diagonal: A[i][j] = sum / L[j][j]
    lea     (%r10,%rdx), %r11     # idx = baseJ + j  (A[j][j])
    movsd   (%rsi,%r11,8), %xmm2  # xmm2 = L[j][j]
    divsd   %xmm2, %xmm0          # sum /= L[j][j]
    lea     (%r9,%rdx), %r11      # idx = baseI + j  (A[i][j])
    movsd   %xmm0, (%rsi,%r11,8)  # store result
    jmp     .Lnext_j

.Ldiag:
    xorpd   %xmm3, %xmm3          # xmm3 = 0.0
    comisd  %xmm3, %xmm0          # compare sum with 0
    jbe     .Lfail                # if sum <= 0 (or NaN), fail

    sqrtsd  %xmm0, %xmm0          # sum = sqrt(sum)
    lea     (%r9,%rdx), %r11      # idx = baseI + j  (A[i][i])
    movsd   %xmm0, (%rsi,%r11,8)  # store result

.Lnext_j:
    inc     %rdx
    jmp     .Linner_j
.Lend_j:
    inc     %rcx
    jmp     .Louter

.Lsuccess:
    xor     %rax, %rax
    ret

.Lfail:
    lea     1(%rcx), %rax         # return i+1
    ret

    .size cholesky, .-cholesky
