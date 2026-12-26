# dot(long n, const double *x, const double *y)  --  x86-64, AT&T, SysV
#
#   %rdi = n  (>= 1), %rsi = x, %rdx = y, result in %xmm0
#
#   Vectorized with AVX 256-bit (4 doubles), unrolled 8-wide,
#   with 4-wide / 2-wide / 1-wide tails.  AVX2 is allowed but not needed.

        .text
        .globl  dot
        .type   dot,@function
        .p2align 4,,15
dot:
        # zero the accumulators (ymm0 = accA, ymm1 = accB, xmm5 = tail)
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm5, %ymm5, %ymm5

        # ---- Phase A: 8 elements per iteration (two 4-wide blocks) ----
        cmp     $8, %rdi
        jl      .Llt8

        .p2align 4
.Lloop8:
        vmovupd (%rsi), %ymm2             # x[i .. i+3]
        vmovupd (%rdx), %ymm3             # y[i .. i+3]
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0       # accA += x*y

        vmovupd 32(%rsi), %ymm2           # x[i+4 .. i+7]
        vmovupd 32(%rdx), %ymm3           # y[i+4 .. i+7]
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1       # accB += x*y

        add     $64, %rsi
        add     $64, %rdx
        sub     $8, %rdi
        cmp     $8, %rdi
        jge     .Lloop8

        # ---- Phase B: one 4-wide block ----
.Llt8:
        cmp     $4, %rdi
        jl      .Llt4

        vmovupd (%rsi), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0            # accA += x*y

        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rdi

        # ---- Phase C: one 2-wide block (SSE 128-bit) ----
.Llt4:
        cmp     $2, %rdi
        jl      .Llt2

        vmovupd (%rsi), %xmm2
        vmovupd (%rdx), %xmm3
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm5, %xmm5            # tail += x*y

        add     $16, %rsi
        add     $16, %rdx
        sub     $2, %rdi

        # ---- Phase D: last single element ----
.Llt2:
        cmp     $1, %rdi
        jl      .Lreduce                       # also safe for n <= 0

        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdx), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5            # tail += x*y

        # ---- horizontal reduction ----
.Lreduce:
        vaddpd          %ymm1, %ymm0, %ymm0        # accA += accB
        vextractf128    $1, %ymm0, %xmm3           # lanes 2..3
        vaddpd          %xmm3, %xmm0, %xmm0        # [s0+s2 , s1+s3]
        vunpckhpd       %xmm0, %xmm0, %xmm3        # [s1+s3 , ...]
        vaddsd          %xmm3, %xmm0, %xmm0        # scalar vector part
        vaddsd          %xmm5, %xmm0, %xmm0        # + tail

        vzeroupper
        ret

        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
