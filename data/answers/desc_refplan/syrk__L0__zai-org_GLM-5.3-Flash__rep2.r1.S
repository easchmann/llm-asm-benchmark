# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for each row i and each j <= i:
#   C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
# while leaving the entries j > i of C untouched (never read or written).
#
# Dot products are vectorized with AVX over the k dimension (4 doubles
# at a time), with a scalar tail for the last (m & 3) elements.

    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    # Args: %rdi = n, %rsi = m, %rdx = C, %rcx = A, %xmm0 = alpha, %xmm1 = beta
    push    %rbx
    mov     %rsi, %rbx
    and     $-4, %rbx               # %rbx = m rounded down to a multiple of 4
    mov     %rdx, %r9               # %r9 = current row of C (row 0 initially)
    mov     %rcx, %r8               # %r8 = row i of A (row 0 initially)
    xor     %edx, %edx              # %rdx = i = 0 (C base already saved in %r9)

.Lrow_loop:                          # ---- loop over i ----
    mov     %rcx, %r10              # %r10 = row j of A, restarts at A for each i
    xor     %r11, %r11              # %r11 = j = 0

.Lcol_loop:                          # ---- loop over j, 0 .. i ----
    xor     %eax, %eax              # %rax = k = 0
    vxorps  %ymm2, %ymm2, %ymm2     # accumulator = 0
    cmp     %rbx, %rax
    jae     .Lvec_tail              # m < 4: skip the vectorized part entirely
.Lvec_loop:                          # k < (m & ~3), four doubles at a time
    vmovups (%r8,%rax,8), %ymm3     # A[i][k .. k+3]
    vmulps  (%r10,%rax,8), %ymm3, %ymm3  # * A[j][k .. k+3]
    vaddps  %ymm3, %ymm2, %ymm2
    add     $4, %rax
    cmp     %rbx, %rax
    jb      .Lvec_loop
.Lvec_tail:
    # Reduce the four lanes of %ymm2 into the scalar sum in %xmm2[63:0].
    vextractf128 $1, %ymm2, %xmm3   # [s2, s3]
    vaddps  %xmm3, %xmm2, %xmm2     # [s0+s2, s1+s3]
    vhaddps %xmm2, %xmm2, %xmm2     # lane0 = (s0+s2) + (s1+s3)
.Lscal_loop:                         # ---- scalar tail: k < m ----
    cmp     %rsi, %rax
    jae     .Lscal_done
    vmovsd  (%r8,%rax,8), %xmm3     # A[i][k]
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3  # * A[j][k]
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %rax
    jmp     .Lscal_loop
.Lscal_done:
    vmulsd  %xmm0, %xmm2, %xmm2     # alpha * d
    vmovsd  (%r9,%r11,8), %xmm3     # C[i][j]
    vmulsd  %xmm1, %xmm3, %xmm3     # beta * C[i][j]
    vaddsd  %xmm2, %xmm3, %xmm3     # beta*C[i][j] + alpha*d
    vmovsd  %xmm3, (%r9,%r11,8)     # store back (only j <= i is touched)

    lea     (%r10,%rsi,8), %r10     # advance row-j pointer by 8*m
    inc     %r11
    cmp     %rdx, %r11              # j <= i ?
    jle     .Lcol_loop

    lea     (%r9,%rdi,8), %r9       # advance C row pointer by 8*n
    lea     (%r8,%rsi,8), %r8       # advance row-i pointer by 8*m
    inc     %rdx                    # i++
    cmp     %rdi, %rdx              # i < n ?
    jb      .Lrow_loop

    pop     %rbx
    vzeroupper
    ret
