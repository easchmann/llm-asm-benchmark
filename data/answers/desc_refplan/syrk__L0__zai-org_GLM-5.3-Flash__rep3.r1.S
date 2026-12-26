# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes (row-major, C is n x n, A is n x m, lower triangle of C only):
#   C[i][j] = beta*C[i][j]
#           + alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k],   for 0 <= j <= i < n
#
# SysV: n=%rdi, m=%rsi, alpha=%xmm0, beta=%xmm1, C=%rdx, A=%rcx
# Register use:
#   %rbx = m & ~3  (vectorized k count)   [callee-saved]
#   %rdx = i (row index)                  [rdx reused after C moved to r9]
#   %r9  = current row of C               (advance 8*n per row i)
#   %r8  = row i of A                     (advance 8*m per row i)
#   %r10 = row j of A                     (reset to A each row i, advance 8*m per j)
#   %r11 = j, %rax = k
#   %ymm2 = 4-lane accumulator, %ymm3/%xmm3 reduction temp,
#   %xmm4/%xmm5 scalar temps, %xmm0 = alpha, %xmm1 = beta (preserved)
# AVX only (no AVX-512), unaligned loads, no function calls.

    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq %rbx

    movq  %rsi, %rbx
    andq  $-4, %rbx             # %rbx = m & ~3 (number of k fully vectorized)
    movq  %rdx, %r9             # %r9 = C (current C row base)
    xorl  %edx, %edx            # i = 0
    movq  %rcx, %r8             # %r8 = row i of A

.row_loop:
    movq  %rcx, %r10            # %r10 = A (row j = 0)
    xorl  %r11d, %r11d          # j = 0

.col_loop:
    xorl  %eax, %eax            # k = 0
    vxorpd %ymm2, %ymm2, %ymm2  # zero accumulator

.vec_loop:                      # k in [0, m & ~3) step 4
    cmpq  %rbx, %rax
    jae   .reduce
    vmovupd (%r8,%rax,8), %ymm3
    vmulpd (%r10,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    addq  $4, %rax
    jmp   .vec_loop

.reduce:                        # horizontal sum of the 4 lanes -> %xmm3
    vextractf128 $1, %ymm2, %xmm3   # %xmm3 = (y2, y3)
    vaddpd %xmm2, %xmm3, %xmm3      # %xmm3 = (y0+y2, y1+y3)
    vhaddpd %xmm3, %xmm3, %xmm3     # %xmm3 lane0 = total sum

    cmpq  %rsi, %rax
    jae   .combine
.tail_loop:                     # scalar remainder: k in [m & ~3, m)
    vmovsd (%r8,%rax,8), %xmm4
    vmulsd (%r10,%rax,8), %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    incq  %rax
    cmpq  %rsi, %rax
    jb    .tail_loop

.combine:
    # C[i][j] = beta * C[i][j] + alpha * d
    vmulsd (%r9,%r11,8), %xmm1, %xmm4   # beta * C[i][j]
    vmulsd %xmm3, %xmm0, %xmm5          # alpha * d
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r9,%r11,8)

    leaq  (%r10,%rsi,8), %r10           # next row j of A
    incq  %r11
    cmpq  %rdx, %r11                    # inner loop while j <= i
    jle   .col_loop

    leaq  (%r8,%rsi,8), %r8             # next row i of A
    leaq  (%r9,%rdi,8), %r9             # next row of C
    incq  %rdx
    cmpq  %rdi, %rdx                    # while i < n
    jb    .row_loop

    popq  %rbx
    vzeroupper
    ret
    .size syrk, .-syrk
