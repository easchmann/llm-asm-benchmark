# dot(long n, const double *x, const double *y)  -- System V AMD64 ABI
#
#   rdi = n   (number of doubles, n >= 1)
#   rsi = x
#   rdx = y
#   returns x.y in xmm0
#
# Uses 256-bit AVX (v)mul/add on 4 doubles at a time, two independent
# accumulators for instruction-level parallelism, then a small scalar
# tail.  Exactly n elements of x and y are read -- no overrun loads.
# AVX only (no FMA, no AVX-512), no calls, no stack frame.

        .text
        .globl  dot
        .type   dot, @function
        .p2align 5
dot:
        vxorpd  %ymm0, %ymm0, %ymm0        # vector accumulator 0 (4 lanes)
        vxorpd  %ymm1, %ymm1, %ymm1        # vector accumulator 1 (4 lanes)
        vxorpd  %xmm2, %xmm2, %xmm2        # scalar tail accumulator

        cmpq    $8, %rdi
        jb      .Ltail

        .p2align 4
.Lloop8:                                 # process 8 doubles per iteration
        prefetcht0  512(%rsi)             # hints only, never fault
        prefetcht0  512(%rdx)

        vmovupd  0(%rsi),  %ymm3
        vmovupd  0(%rdx),  %ymm4
        vmovupd  32(%rsi), %ymm5
        vmovupd  32(%rdx), %ymm6

        vmulpd  %ymm4, %ymm3, %ymm3
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1

        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %rdi
        cmpq    $8, %rdi
        jae     .Lloop8

.Ltail:                                  # 0 .. 7 elements left
        cmpq    $4, %rdi
        jb      .Lscalar

        vmovupd  (%rsi), %ymm3            # one vector of 4 doubles
        vmovupd  (%rdx), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi

.Lscalar:                                # 0 .. 3 elements left
        testq   %rdi, %rdi
        jz      .Lreduce

.Lloop1:
        vmovsd  (%rsi), %xmm3
        vmovsd  (%rdx), %xmm4
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop1

.Lreduce:                                # horizontal sum of the 8 lanes
        vaddpd   %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm3
        vaddpd   %xmm3, %xmm0, %xmm0      # [s0, s1]
        vshufpd  $1, %xmm0, %xmm0, %xmm3  # [s1, s0]
        vaddsd   %xmm3, %xmm0, %xmm0      # s0 + s1
        vaddsd   %xmm2, %xmm0, %xmm0      # + scalar tail terms

        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
