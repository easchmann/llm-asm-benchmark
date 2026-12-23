        .text
        .globl  dot
        .type   dot, @function
        .p2align 4

# dot(long n, const double *x, const double *y)
#
#   return sum_{i=0..n-1} x[i] * y[i]
#
# System V AMD64:  n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
# Pure leaf function: no stack, no calls, no callee-saved registers touched.
#
# Passes (never over-read):
#   A: floor(n/8)   iterations, 8 doubles (2 x 256-bit) per iteration
#   B: (n%8)/4     iterations (0 or 1), 4 doubles (256-bit) per iteration
#   C: n%4         iterations (0..3), 1 double (scalar) per iteration
# Coverage identity: 8*floor(n/8) + 4*((n%8)/4) + (n%4) == n.

dot:
        movq    %rdi, %rcx              # save n for the remaining passes
        movq    %rdi, %rax
        shrq    $3, %rax                # rax = n8 = n >> 3

        vxorpd  %ymm0, %ymm0, %ymm0     # accumulator A0 (4 lanes)
        vxorpd  %ymm1, %ymm1, %ymm1     # accumulator A1 (4 lanes)
        vxorpd  %xmm7, %xmm7, %xmm7     # scalar tail sum

        testq   %rax, %rax
        jz      .LpassB

        .p2align 4
.LloopA:
        vmovupd (%rsi), %ymm2           # x[k .. k+3]
        vmovupd 32(%rsi), %ymm3         # x[k+4 .. k+7]
        vmovupd (%rdx), %ymm4           # y[k .. k+3]
        vmovupd 32(%rdx), %ymm5         # y[k+4 .. k+7]
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm5, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rax
        jnz     .LloopA

.LpassB:
        movq    %rcx, %rax
        andq    $7, %rax
        shrq    $2, %rax                # n4 = (n & 7) >> 2  -> 0 or 1
        testq   %rax, %rax
        jz      .LpassC

.LloopB:
        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rax
        jnz     .LloopB

.LpassC:
        movq    %rcx, %rax
        andq    $3, %rax                # n1 = n & 3
        testq   %rax, %rax
        jz      .Lreduce

.LloopC:
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm7, %xmm7
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jnz     .LloopC

.Lreduce:
        vaddpd      %ymm1, %ymm0, %ymm0        # A0 = A0 + A1
        vextractf128 $1, %ymm0, %xmm6          # high 128 bits
        vaddpd      %xmm6, %xmm0, %xmm0        # 2 lane-sums
        vunpckhpd   %xmm0, %xmm0, %xmm6        # high double
        vaddsd      %xmm6, %xmm0, %xmm0        # single lane sum S
        vaddsd      %xmm7, %xmm0, %xmm0        # + scalar tail (0.0 if none)
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
