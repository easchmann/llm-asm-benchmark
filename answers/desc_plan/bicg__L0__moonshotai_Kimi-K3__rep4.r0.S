    .text
    .globl  bicg
    .type   bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# Arguments (System V AMD64):
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r at 8(%rsp)
#
# Register use:
#   rdi = row stride of A in bytes (8*m)
#   rsi = rows remaining (counts n down to 0)
#   rdx = pointer to current row of A
#   rcx = base of s (fixed)
#   r8  = write cursor into q
#   r9  = base of p (fixed)
#   r10 = read cursor into r
#   r11 = byte count of vector part of a row ((8*m) & ~31)
#   rax = inner-loop byte offset (8*j)
#   ymm0 = A chunk / zero vector      ymm3 = r[i] broadcast
#   ymm1, ymm4 = scratch              ymm5 = vector q accumulator
#   xmm6 = scalar q remainder accumulator

bicg:
    movq    8(%rsp), %r10           # r10 = r (7th argument, on stack)
    leaq    (,%rdi,8), %rdi         # rdi = 8*m (row stride in bytes)
    movq    %rdi, %r11
    andq    $-32, %r11              # r11 = (8*m) & ~31 (vector-part byte count)

    /* Loop 1: s[i] = 0.0 for i in [0, m) */
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = four 0.0 doubles (low lane 0.0 too)
    xorl    %eax, %eax              # j-offset = 0
.Lzero_vec:
    cmpq    %r11, %rax
    jae     .Lzero_scal
    vmovupd %ymm0, (%rcx,%rax)      # s[j..j+3] = 0.0
    addq    $32, %rax
    jmp     .Lzero_vec
.Lzero_scal:
    cmpq    %rdi, %rax
    jae     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rax)      # s[j] = 0.0
    addq    $8, %rax
    jmp     .Lzero_scal
.Lzero_done:

    /* Loop 2: outer loop over rows i = 0 .. n-1 (n >= 1, do-while) */
.Lrow:
    vbroadcastsd (%r10), %ymm3      # ymm3 = r[i] in all four lanes
    vxorpd  %ymm5, %ymm5, %ymm5     # vector q accumulator = 0
    vxorpd  %xmm6, %xmm6, %xmm6     # scalar q accumulator = 0
    xorl    %eax, %eax              # j-offset = 0

    /* Inner vector loop: 4 columns (32 bytes) per iteration */
.Linner_vec:
    cmpq    %r11, %rax
    jae     .Linner_scal
    vmovupd (%rdx,%rax), %ymm0      # ymm0 = A[i][j..j+3]
    vmulpd  %ymm0, %ymm3, %ymm4     # ymm4 = r[i] * A[i][j..j+3]
    vaddpd  (%rcx,%rax), %ymm4, %ymm4   # ymm4 += s[j..j+3]
    vmovupd %ymm4, (%rcx,%rax)      # s[j..j+3] updated
    vmulpd  (%r9,%rax), %ymm0, %ymm1    # ymm1 = A[i][j..j+3] * p[j..j+3]
    vaddpd  %ymm1, %ymm5, %ymm5     # q lanes accumulate
    addq    $32, %rax
    jmp     .Linner_vec

    /* Inner scalar remainder loop: m mod 4 iterations (0..3) */
.Linner_scal:
    cmpq    %rdi, %rax
    jae     .Lreduce
    vmovsd  (%rdx,%rax), %xmm0      # xmm0 = A[i][j]
    vmulsd  %xmm0, %xmm3, %xmm4     # xmm4 = r[i] * A[i][j]  (low lane of ymm3 = r[i])
    vaddsd  (%rcx,%rax), %xmm4, %xmm4   # xmm4 += s[j]
    vmovsd  %xmm4, (%rcx,%rax)      # s[j] updated
    vmulsd  (%r9,%rax), %xmm0, %xmm1    # xmm1 = A[i][j] * p[j]
    vaddsd  %xmm1, %xmm6, %xmm6     # scalar q accumulator
    addq    $8, %rax
    jmp     .Linner_scal

    /* Reduce 4 q lanes + scalar remainder, store q[i] */
.Lreduce:
    vextractf128 $1, %ymm5, %xmm1   # xmm1 = high two lanes
    vaddpd  %xmm1, %xmm5, %xmm5     # fold to two partial sums
    vunpckhpd %xmm5, %xmm5, %xmm1   # xmm1 low = lane 1
    vaddsd  %xmm1, %xmm5, %xmm5     # fold to one scalar
    vaddsd  %xmm6, %xmm5, %xmm5     # add remainder contribution
    vmovsd  %xmm5, (%r8)            # q[i] stored once

    addq    %rdi, %rdx              # next row of A
    addq    $8, %r10                # next r[i]
    addq    $8, %r8                 # next q[i]
    decq    %rsi
    jnz     .Lrow

    vzeroupper
    ret

    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
