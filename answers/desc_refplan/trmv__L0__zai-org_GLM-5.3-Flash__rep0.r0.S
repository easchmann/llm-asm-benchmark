# void trmv(long n, const double *L, const double *x, double *y)
#
# Computes y[i] = sum_{j=0..i} L[i][j] * x[j], with L row-major (n x n),
# lower triangle only. Entries above the diagonal are never read.
#
# Register usage (System V):
#   rdi = n (kept), rsi = L (current row pointer), rdx = x, rcx = y
#   rax = 8 * n (row stride in bytes)
#   r8  = row index i
#   r9  = column index j
#   r10 = i + 1 (number of valid entries in the row)
#   r11 = (i + 1) & -4 (multiple-of-4 bound for the vector loop)
#   ymm0 = accumulator, ymm1 = temp
#
# Only caller-saved registers are used; no stack and no calls needed.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    lea    rax, [rdi*8]          # row stride in bytes = 8 * n
    xor    r8d, r8d              # i = 0

.Lrow_loop:
    # number of valid entries in this row: r10 = i + 1
    lea    r10, [r8+1]
    # vector loop bound: r11 = r10 & -4
    mov    r11, r10
    and    r11, -4

    vxorpd ymm0, ymm0, ymm0      # accumulator = 0
    xor    r9d, r9d              # j = 0

.Lvec_loop:
    cmp    r9, r11
    jae    .Lvec_done
    vmovupd ymm1, [rsi + r9*8]           # L[i][j..j+3]
    vmulpd ymm1, ymm1, [rdx + r9*8]      # * x[j..j+3]
    vaddpd ymm0, ymm0, ymm1
    add    r9, 4
    jmp    .Lvec_loop

.Lvec_done:
    # horizontal reduction of the 4-lane partial sums
    vextractf128 xmm1, ymm0, 1
    vaddpd xmm0, xmm0, xmm1              # lane0+lane2, lane1+lane3
    vunpckhpd xmm1, xmm0, xmm0           # xmm1 = lane1 of xmm0
    vaddsd xmm0, xmm0, xmm1              # running scalar sum

    # scalar tail: j from r11 while j <= i (j < r10)
.Ltail_loop:
    cmp    r9, r10
    jae    .Ltail_done
    vmovsd xmm1, [rsi + r9*8]
    vmulsd xmm1, xmm1, [rdx + r9*8]
    vaddsd xmm0, xmm0, xmm1
    inc    r9
    jmp    .Ltail_loop

.Ltail_done:
    vmovsd [rcx + r8*8], xmm0            # y[i] = sum
    add    rsi, rax                      # advance to next row of L
    inc    r8
    cmp    r8, rdi
    jb     .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv
