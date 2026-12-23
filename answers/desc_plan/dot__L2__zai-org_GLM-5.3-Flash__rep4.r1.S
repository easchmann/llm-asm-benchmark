# dot(long n, const double *x, const double *y) -> double
# Compute the dot product of two length-n double vectors.
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Uses AVX (256-bit) for the main loop, AVX-encoded 128-bit ops for the
# tail, and scalar ops for the final element. No AVX-512.

    .text
    .globl  dot
    .type   dot, @function
dot:
    # rdi = n (>= 1), rsi = x, rdx = y
    # Zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0          # acc0 (elements at block offset  0)
    vxorpd  %ymm1, %ymm1, %ymm1          # acc1 (block offset 32 bytes)
    vxorpd  %ymm2, %ymm2, %ymm2          # acc2 (block offset 64 bytes)
    vxorpd  %ymm3, %ymm3, %ymm3          # acc3 (block offset 96 bytes)
    vxorpd  %xmm6, %xmm6, %xmm6          # SSE2 tail accumulator (2 lanes)

    # main_cnt = n >> 4 (number of 16-double blocks)
    movq    %rdi, %rax
    shrq    $4, %rax
    testq   %rax, %rax
    jz      .Lsse_tail

.Lmain_loop:
    # Block k = 0 (elements 0..3 of the 16-double block)
    vmovupd 0(%rsi), %ymm4
    vmovupd 0(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    # Block k = 1 (elements 4..7)
    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    # Block k = 2 (elements 8..11)
    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    # Block k = 3 (elements 12..15)
    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    # Advance pointers by 16 doubles = 128 bytes
    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rax
    jnz     .Lmain_loop

.Lsse_tail:
    # rcx = (n & 15) >> 1 : number of 2-double pairs left
    movq    %rdi, %rcx
    andq    $15, %rcx
    shrq    $1, %rcx
    testq   %rcx, %rcx
    jz      .Lscalar_tail

.Lsse_loop:
    vmovupd (%rsi), %xmm4
    vmovupd (%rdx), %xmm5
    vmulpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm4, %xmm6, %xmm6
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jnz     .Lsse_loop

.Lscalar_tail:
    # rax = n & 1 : possibly one leftover element
    testq   $1, %rdi
    jz      .Lreduce
    vmovsd  (%rsi), %xmm4
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0          # accumulate directly into result

.Lreduce:
    # Combine the four AVX accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    # Horizontal reduction of ymm0 to a scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1        # high double of xmm0 -> low
    vaddsd  %xmm1, %xmm0, %xmm0
    # Horizontally reduce the 2-lane SSE2 tail accumulator before adding it:
    # xmm6 = {sum of even-lane products, sum of odd-lane products}; the high
    # lane must be folded in, otherwise it is lost by the scalar vaddsd.
    vunpckhpd %xmm6, %xmm6, %xmm6        # high lane into low position
    vaddsd  %xmm6, %xmm6, %xmm6          # xmm6 = full pair-sum total
    vaddsd  %xmm6, %xmm0, %xmm0
    vzeroupper
    ret
    .size   dot, .-dot
