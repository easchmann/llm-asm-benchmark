# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Computes:  s = A^T * r   (s[j] = sum_i A[i*m+j] * r[i], j = 0..m-1)
#            q = A   * p   (q[i] = sum_j A[i*m+j] * p[j], i = 0..n-1)
#
# s is zeroed first (output-only, undefined initial contents).
# Each row i of A is processed:
#   - q[i] is accumulated vectorized (blocks of 4 doubles) + scalar tail
#   - s[j:j+4] += A[i,j:j+4] * r[i]
#
# System V argument mapping:
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
# Register usage:
#   rax = column index j
#   r10 = pointer to r[i], r11 = m & ~3 (vector block limit)
#   ymm0 = q vector accumulator, ymm1 = broadcast r[i], xmm5 = q tail acc
#   ymm2 = A block, ymm3 = p block, ymm4 = s block, ymm6 = zero, ymm7 = A*r[i]
#
    .text
    .globl bicg
    .type bicg, @function
bicg:
    mov     8(%rsp), %r10          # r (7th argument, on the stack)
    mov     %rdi, %r11             # m
    and     $-4, %r11              # r11 = m & ~3  (vector block limit)

    # ---- zero s (m doubles) ----
    vxorpd  %ymm6, %ymm6, %ymm6
    xor     %eax, %eax
.Lzero_vec:
    cmp     %r11, %rax
    jge     .Lzero_tail
    vmovupd %ymm6, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmp     %rdi, %rax
    jge     .Louter_loop
.Lzero_scalar:
    vmovsd  %xmm6, (%rcx,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jl      .Lzero_scalar

.Louter_loop:
    # broadcast r[i] into all lanes of ymm1
    vbroadcastsd (%r10), %ymm1

    # clear accumulators: ymm0 = vector q acc, xmm5 = scalar q tail acc
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm5, %xmm5, %xmm5

    xor     %eax, %eax             # j = 0

.Linner_loop:
    cmp     %r11, %rax
    jge     .Lscalar_tail

    vmovupd (%rdx,%rax,8), %ymm2   # A[i][j..j+3]
    vmovupd (%r9,%rax,8), %ymm3    # p[j..j+3]
    vmulpd  %ymm3, %ymm2, %ymm3    # A * p
    vaddpd  %ymm3, %ymm0, %ymm0    # qacc += A * p

    vmulpd  %ymm1, %ymm2, %ymm7    # A * r[i]
    vmovupd (%rcx,%rax,8), %ymm4   # s[j..j+3] (already zeroed rows)
    vaddpd  %ymm7, %ymm4, %ymm4    # s += A * r[i]
    vmovupd %ymm4, (%rcx,%rax,8)

    add     $4, %rax
    jmp     .Linner_loop

.Lscalar_tail:
    # xmm1 low lane already holds r[i]; ymm1 is no longer needed
    cmp     %rdi, %rax
    jge     .Lreduce_q
.Ltail_loop:
    vmovsd  (%rdx,%rax,8), %xmm2   # a = A[i][j]
    vmovsd  (%r9,%rax,8), %xmm3    # p[j]
    vmulsd  %xmm3, %xmm2, %xmm3    # a * p[j]
    vaddsd  %xmm3, %xmm5, %xmm5    # scalar q tail acc += a * p[j]

    vmulsd  %xmm1, %xmm2, %xmm2    # a * r[i]
    vmovsd  (%rcx,%rax,8), %xmm4   # s[j]
    vaddsd  %xmm2, %xmm4, %xmm4    # s[j] += a * r[i]
    vmovsd  %xmm4, (%rcx,%rax,8)

    inc     %rax
    cmp     %rdi, %rax
    jl      .Ltail_loop

.Lreduce_q:
    # horizontal reduction of ymm0 into a single double
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0    # lanes: {a0+a2, a1+a3}
    vhaddpd %xmm0, %xmm0, %xmm0    # lane 0: full sum
    vaddsd  %xmm5, %xmm0, %xmm0    # add scalar tail sum
    vmovsd  %xmm0, (%r8)           # q[i] = sum_j A[i][j]*p[j]

    add     $8, %r8                # advance q to next row
    lea     (%rdx,%rdi,8), %rdx    # advance A row pointer by m doubles
    add     $8, %r10               # advance r to r[i+1]
    dec     %rsi
    jnz     .Louter_loop

    ret
    .size bicg, .-bicg
