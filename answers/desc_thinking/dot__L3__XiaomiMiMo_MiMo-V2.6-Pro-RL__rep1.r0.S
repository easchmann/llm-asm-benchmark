# double dot(long n, const double *x, const double *y);
#
# System V AMD64:
#   rdi = n (>= 1), rsi = x, rdx = y, result returned in xmm0
#
# Implementation: 8-wide AVX2 main loop (two accumulators), then a 4-wide AVX
# tail, a 2-wide SSE tail and a 1-wide SSE scalar tail.  Only SSE2 / AVX / AVX2
# instructions are used (no FMA, no AVX-512).  No calls, no stack usage.

        .text
        .globl  dot
        .type   dot, @function
        .p2align 4
dot:
        # ---- accumulators ------------------------------------------------
        vxorpd  %ymm2, %ymm2, %ymm2      # accumulator A: 4 partial products
        vxorpd  %ymm3, %ymm3, %ymm3      # accumulator B: 4 partial products
        vxorpd  %xmm5, %xmm5, %xmm5      # 2-element tail product (0 if none)
        vxorpd  %xmm6, %xmm6, %xmm6      # 1-element tail product (0 if none)

        # ---- main loop: 8 elements per iteration --------------------------
        movq    %rdi, %rcx
        shrq    $3, %rcx                 # rcx = n / 8
        jz      .L_tail4

        .p2align 4
.L_loop8:
        vmovupd  0(%rsi), %ymm0          # x[i .. i+3]
        vmovupd  0(%rdx), %ymm1          # y[i .. i+3]
        vmulpd   %ymm1, %ymm0, %ymm0     # products
        vaddpd   %ymm0, %ymm2, %ymm2     # accumulate into A
        vmovupd  32(%rsi), %ymm4         # x[i+4 .. i+7]
        vmovupd  32(%rdx), %ymm7         # y[i+4 .. i+7]
        vmulpd   %ymm7, %ymm4, %ymm4     # products
        vaddpd   %ymm4, %ymm3, %ymm3     # accumulate into B
        addq     $64, %rsi
        addq     $64, %rdx
        decq     %rcx
        jnz      .L_loop8

        # ---- remainder: n & 7 elements, handled by width ------------------
        .p2align 4
.L_tail4:
        testb    $4, %dil                # at least 4 elements left?
        jz       .L_tail2
        vmovupd  0(%rsi), %ymm0
        vmovupd  0(%rdx), %ymm1
        vmulpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm0, %ymm2, %ymm2     # 256-bit op: keeps all of ymm2
        addq     $32, %rsi
        addq     $32, %rdx

.L_tail2:
        testb    $2, %dil                # at least 2 elements left?
        jz       .L_tail1
        vmovupd  0(%rsi), %xmm4
        vmovupd  0(%rdx), %xmm7
        vmulpd   %xmm7, %xmm4, %xmm5     # product of the pair
        addq     $16, %rsi
        addq     $16, %rdx

.L_tail1:
        testb    $1, %dil                # one element left?
        jz       .L_reduce
        vmovsd   0(%rsi), %xmm4
        vmovsd   0(%rdx), %xmm7
        vmulsd   %xmm7, %xmm4, %xmm6

        # ---- horizontal reduction ---------------------------------------
.L_reduce:
        vaddpd   %ymm3, %ymm2, %ymm2     # combine the two accumulators
        vextractf128 $1, %ymm2, %xmm4    # high 128 bits
        vaddpd   %xmm4, %xmm2, %xmm2     # 4 lanes -> 2 lanes
        vaddpd   %xmm5, %xmm2, %xmm2     # add the 2-element tail
        vunpckhpd %xmm2, %xmm2, %xmm4    # broadcast lane 1
        vaddsd   %xmm4, %xmm2, %xmm2     # 2 lanes -> 1 lane
        vaddsd   %xmm6, %xmm2, %xmm0     # add the 1-element tail -> result
        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
