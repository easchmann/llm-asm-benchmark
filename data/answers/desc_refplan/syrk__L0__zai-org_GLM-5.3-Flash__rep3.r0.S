# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes (row-major, C is n x n, A is n x m, lower triangle of C only):
#   C[i][j] = beta*C[i][j]
#           + alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k],   for 0 <= j <= i < n
#
# SysV: n=rdi, m=rsi, alpha=xmm0, beta=xmm1, C=rdx, A=rcx
# Register use:
#   rbx = m & ~3  (vectorized k count)   [callee-saved]
#   rdx = i (row index)                  [rdx reused after C moved to r9]
#   r9  = current row of C               (advance 8*n per row i)
#   r8  = row i of A                     (advance 8*m per row i)
#   r10 = row j of A                     (reset to A each row i, advance 8*m per j)
#   r11 = j, rax = k, rsi = m, rdi = n, rcx = A (kept intact)
#   ymm2 = 4-lane accumulator, ymm3 reduction temp, xmm4/xmm5 scalar temps
#   xmm0 = alpha, xmm1 = beta (preserved)
# Internals use AVX; no AVX-512, no function calls. Unaligned loads are fine.

.text
.globl syrk
.type syrk, @function
syrk:
    push rbx

    mov    rbx, rsi
    and    rbx, -4              # rbx = m & ~3  (number of k fully vectorized)
    mov    r9, rdx              # r9 = C (current C row base)
    xor    edx, edx             # i = 0
    mov    r8, rcx              # r8 = row i of A

.row_loop:
    mov    r10, rcx             # r10 = A (row j = 0)
    xor    r11d, r11d           # j = 0

.col_loop:
    xor    eax, eax             # k = 0
    vxorpd ymm2, ymm2, ymm2     # zero accumulator

.vec_loop:                      # k in [0, m & ~3) step 4
    cmp    rax, rbx
    jae    .reduce
    vmovupd ymm3, [r8 + rax*8]
    vmulpd ymm3, ymm3, [r10 + rax*8]
    vaddpd ymm2, ymm2, ymm3
    add    rax, 4
    jmp    .vec_loop

.reduce:                        # horizontal sum of 4 lanes -> xmm3
    vextractf128 xmm3, ymm2, 1   # xmm3 = s2, s3
    vaddpd xmm3, xmm3, xmm2      # xmm3 = s0+s2, s1+s3  (low 128 of ymm2)
    vhaddpd xmm3, xmm3, xmm3     # xmm3 lane0 = total sum

    cmp    rax, rsi
    jae    .combine
.tail_loop:                     # scalar remainder: k in [m&~3, m)
    vmovsd xmm4, [r8 + rax*8]
    vmulsd xmm4, xmm4, [r10 + rax*8]
    vaddsd xmm3, xmm3, xmm4
    inc    rax
    cmp    rax, rsi
    jb     .tail_loop

.combine:
    # C[i][j] = beta * C[i][j] + alpha * d
    vmulsd xmm4, xmm1, [r9 + r11*8]   # beta * C[i][j]
    vmulsd xmm5, xmm0, xmm3           # alpha * d
    vaddsd xmm5, xmm5, xmm4
    vmovsd [r9 + r11*8], xmm5

    lea    r10, [r10 + rsi*8]         # next row j of A
    inc    r11
    cmp    r11, rdx                   # inner loop while j <= i
    jle    .col_loop

    lea    r8, [r8 + rsi*8]           # next row i of A
    lea    r9, [r9 + rdi*8]           # next row of C
    inc    rdx
    cmp    rdx, rdi                   # while i < n
    jb     .row_loop

    pop    rbx
    vzeroupper
    ret
.size syrk, .-syrk
