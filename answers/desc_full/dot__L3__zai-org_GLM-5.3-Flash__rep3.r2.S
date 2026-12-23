# double dot(long n, const double *x, const double *y)
# Computes sum of x[i]*y[i] for i in 0..n-1.
# Strategy: AVX loop processing 4 doubles per iteration, scalar loop for the
# remainder (1..3 elements), then a fully sequential horizontal reduction:
# the vector accumulator is spilled to memory and every lane is added into
# the scalar accumulator with vaddsd, one at a time. This keeps the final
# summation completely explicit and correct for any runtime n.

    .text
    .globl dot
    .type  dot, @function
dot:
    # %rdi = n, %rsi = x, %rdx = y
    vxorpd  %xmm0, %xmm0, %xmm0        # scalar accumulator (tail sum) = 0
    vxorpd  %ymm1, %ymm1, %ymm1        # vector accumulator (4 partial sums) = 0

.Lloop4:
    cmp     $4, %rdi                   # while (n >= 4) process 4 doubles
    jb      .Ltail
    vmovupd (%rsi), %ymm2              # load 4 doubles from x (unaligned ok)
    vmovupd (%rdx), %ymm3              # load 4 doubles from y
    vmulpd  %ymm3, %ymm2, %ymm2        # element-wise x*y
    vaddpd  %ymm2, %ymm1, %ymm1        # accumulate into vector partial sums
    add     $32, %rsi                  # advance x by 4 doubles
    add     $32, %rdx                  # advance y by 4 doubles
    sub     $4, %rdi
    jmp     .Lloop4

.Ltail:
    test    %rdi, %rdi                 # remaining 1..3 elements?
    jz      .Lreduce
.Ltail_loop:
    vmovsd  (%rsi), %xmm2              # x[i]  (zero-extends, no stale lanes)
    vmulsd  (%rdx), %xmm2, %xmm2       # x[i] * y[i]
    vaddsd  %xmm2, %xmm0, %xmm0        # add into scalar accumulator
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail_loop

.Lreduce:
    # Spill the vector accumulator and sum all 8 lanes sequentially into xmm0.
    # (Red zone: we use no stack elsewhere and call nothing, so writing
    # 32 bytes below %rsp is safe under the System V ABI.)
    vmovupd %ymm1, (%rsp)
    vaddsd  8(%rsp), %xmm0, %xmm0
    vaddsd  16(%rsp), %xmm0, %xmm0
    vaddsd  24(%rsp), %xmm0, %xmm0
    vaddsd  (%rsp), %xmm0, %xmm0       # finally add lane 0

    vzeroupper                           # clear dirty upper YMM state
    ret
    .size  dot, .-dot
