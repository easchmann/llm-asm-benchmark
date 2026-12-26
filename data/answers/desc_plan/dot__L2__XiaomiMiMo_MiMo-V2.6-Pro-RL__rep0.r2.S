# dot(long n, const double *x, const double *y)   x86-64 AT&T, SysV
#
#   %rdi = n (>= 1), %rsi = x, %rdx = y;  result returned in %xmm0
#
# AVX 256-bit vectorization (4 doubles), main loop unrolled 8-wide,
# followed by 4-wide / 2-wide / 1-wide tails.  Leaf function: no stack
# frame, no callee-saved registers used.

        .text
        .globl  dot
        .type   dot,@function
        .p2align 4,,15
dot:
        vxorpd  %ymm0, %ymm0, %ymm0          # accA (4 lanes)
        vxorpd  %ymm1, %ymm1, %ymm1          # accB (4 lanes)
        vxorpd  %xmm5, %xmm5, %xmm5          # tail accumulator (SSE lanes)

        # ---- Phase A: 8 elements per iteration ----
        cmp     $8, %rdi
        jl      .Llt8

        .p2align 4
.Lloop8:
        vmovupd (%rsi), %ymm2                 # x[i .. i+3]
        vmovupd (%rdx), %ymm3                 # y[i .. i+3]
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0           # accA += x*y

        vmovupd 32(%rsi), %ymm2               # x[i+4 .. i+7]
        vmovupd 32(%rdx), %ymm3               # y[i+4 .. i+7]
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1           # accB += x*y

        add     $64, %rsi
        add     $64, %rdx
        sub     $8, %rdi
        cmp     $8, %rdi
        jge     .Lloop8

        # ---- Phase B: at most one 4-wide block ----
.Llt8:
        cmp     $4, %rdi
        jl      .Llt4

        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0           # accA += x*y

        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rdi

        # ---- Phase C: at most one 2-wide block (128-bit) ----
.Llt4:
        cmp     $2, %rdi
        jl      .Llt2

        vmovupd (%rsi), %xmm2
        vmovupd (%rdx), %xmm3
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm5, %xmm5            # tail lanes 0 and 1 get products

        add     $16, %rsi
        add     $16, %rdx
        sub     $2, %rdi

        # ---- Phase D: at most one single element ----
.Llt2:
        cmp     $1, %rdi
        jl      .Lreduce                        # also graceful for n <= 0

        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5            # tail lane 0

        # ---- horizontal reduction ----
.Lreduce:
        vaddpd          %ymm1, %ymm0, %ymm0     # accA += accB
        vextractf128    $1, %ymm0, %xmm3        # lanes 2..3
        vaddpd          %xmm3, %xmm0, %xmm0     # [s0+s2 , s1+s3]
        vunpckhpd       %xmm0, %xmm0, %xmm3     # [s1+s3 , ...]
        vaddsd          %xmm3, %xmm0, %xmm0     # scalar vector part

        # tail accumulator holds up to two live lanes -> reduce BOTH of them
        vunpckhpd       %xmm5, %xmm5, %xmm4     # lane0 = tail lane 1
        vaddsd          %xmm4, %xmm5, %xmm5     # lane0 = sum of both lanes

        vaddsd          %xmm5, %xmm0, %xmm0     # + tail

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
