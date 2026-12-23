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
    mov    %rdi, %rax            # rax = n
    shl    $3, %rax              # row stride in bytes = 8 * n
    xor    %r8d, %r8d            # i = 0

.Lrow_loop:
    # number of valid entries in this row: r10 = i + 1
    lea    1(%r8), %r10
    # vector loop bound: r11 = r10 & -4
    mov    %r10, %r11
    and    $-4, %r11

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0
    xor    %r9d, %r9d            # j = 0

.Lvec_loop:
    cmp    %r11, %r9
    jae    .Lvec_done
    vmovupd (%rsi,%r9,8), %ymm1          # L[i][j..j+3]
    vmulpd (%rdx,%r9,8), %ymm1, %ymm1    # * x[j..j+3]
    vaddpd %ymm1, %ymm0, %ymm0
    add    $4, %r9
    jmp    .Lvec_loop

.Lvec_done:
    # horizontal reduction of the 4-lane partial sums
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0           # lane0+lane2, lane1+lane3
    vunpckhpd %xmm0, %xmm0, %xmm1        # xmm1 = lane1 of xmm0
    vaddsd %xmm1, %xmm0, %xmm0           # running scalar sum

    # scalar tail: j from r11 while j <= i (j < r10)
.Ltail_loop:
    cmp    %r10, %r9
    jae    .Ltail_done
    vmovsd (%rsi,%r9,8), %xmm1
    vmulsd (%rdx,%r9,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc    %r9
    jmp    .Ltail_loop

.Ltail_done:
    vmovsd %xmm0, (%rcx,%r8,8)           # y[i] = sum
    add    %rax, %rsi                    # advance to next row of L
    inc    %r8
    cmp    %rdi, %r8
    jb     .Lrow_loop

    vzeroupper
    ret
    .size trmv, .-trmv
