# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes (row-major, C is n x n, A is n x m):
#   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
# for 0 <= j <= i < n (lower triangle including diagonal), leaving entries
# above the diagonal untouched.
#
# Uses AVX (256-bit) for the inner dot products, no AVX-512.

    .text
    .p2align 4
    .globl syrk
syrk:
    push %rbx

    mov %rsi, %rbx          # rbx = m & ~3  (number of doubles handled by vector loop)
    and $-4, %rbx

    mov %rdx, %r9           # r9 = current row of C (advances by 8*n per row i)
    mov %rcx, %r8           # r8 = row i of A (advances by 8*m per row i)
    xor %edx, %edx          # i = 0  (rdx previously held the C pointer!)

.Lrow_loop:
    # rdx = i, rdi = n, rsi = m, rcx = A base
    # r9 = &C[i][0], r8 = &A[i][0]
    mov %rcx, %r10          # r10 = row j of A (restarts at A for every i)
    xor %r11d, %r11d        # r11 = j

.Lcol_loop:
    # dot product d = sum_k A[i][k] * A[j][k], k = 0 .. m-1
    vxorpd %xmm2, %xmm2, %xmm2
    xor %eax, %eax

.Lvec_loop:
    cmp %rbx, %rax
    jge .Lreduce
    vmovups (%r10,%rax,8), %ymm3
    vmulpd (%r8,%rax,8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    add $4, %rax
    jmp .Lvec_loop

.Lreduce:
    # horizontally reduce the four lanes of ymm2 into lane 0 of xmm2:
    # xmm2 = [a, b, c, d] -> [a+c, b+d] -> [(a+c)+(b+d), (a+c)+(b+d)]
    # NOTE: exactly ONE vhaddpd; a second one would double the result.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     # lane0 = (a+c) + (b+d) = full sum

.Lscalar_tail:
    cmp %rsi, %rax
    jge .Lstore
    vmovsd (%r10,%rax,8), %xmm3
    vmulsd (%r8,%rax,8), %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    inc %rax
    jmp .Lscalar_tail

.Lstore:
    # C[i][j] = beta * C[i][j] + alpha * d
    vmulsd %xmm2, %xmm0, %xmm2      # xmm2 = alpha * d
    vmovsd (%r9,%r11,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4      # xmm4 = beta * C[i][j]
    vaddsd %xmm2, %xmm4, %xmm4
    vmovsd %xmm4, (%r9,%r11,8)

    # advance A row-j pointer by m doubles (rax == m after the k loops)
    lea (%r10,%rax,8), %r10

    inc %r11
    cmp %rdx, %r11                  # j <= i ?
    jle .Lcol_loop

    # next row i
    lea (%r9,%rdi,8), %r9           # advance C row by n doubles
    lea (%r8,%rsi,8), %r8           # advance A row i by m doubles
    inc %rdx
    cmp %rdi, %rdx                  # i < n ?
    jl .Lrow_loop

    vzeroupper
    pop %rbx
    ret
