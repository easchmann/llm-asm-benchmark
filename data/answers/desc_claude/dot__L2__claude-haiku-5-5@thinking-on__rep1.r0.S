# double dot(long n, const double *x, const double *y)
# System V AMD64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
# Uses AVX (VEX-encoded SSE/AVX arithmetic only, no FMA, no AVX-512).
# Summation order differs from a naive sequential loop, so the rounding may differ slightly.

        .text
        .globl  dot
        .type   dot, @function
dot:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        xorq    %rax, %rax              # i = 0
        movq    %rdi, %rcx
        andq    $-16, %rcx              # rcx = n rounded down to a multiple of 16

# ---- main loop: 16 doubles per iteration, 4 independent accumulators ----
.Lloop16:
        cmpq    %rcx, %rax
        jae     .Lloop4_check
        vmovupd   (%rsi,%rax,8), %ymm4
        vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd    %ymm4, %ymm0, %ymm0

        vmovupd   32(%rsi,%rax,8), %ymm5
        vmulpd    32(%rdx,%rax,8), %ymm5, %ymm5
        vaddpd    %ymm5, %ymm1, %ymm1

        vmovupd   64(%rsi,%rax,8), %ymm6
        vmulpd    64(%rdx,%rax,8), %ymm6, %ymm6
        vaddpd    %ymm6, %ymm2, %ymm2

        vmovupd   96(%rsi,%rax,8), %ymm7
        vmulpd    96(%rdx,%rax,8), %ymm7, %ymm7
        vaddpd    %ymm7, %ymm3, %ymm3

        addq    $16, %rax
        jmp     .Lloop16

# ---- 4-element vector tail ----
.Lloop4_check:
.Lloop4:
        leaq    4(%rax), %r8
        cmpq    %rdi, %r8
        ja      .Lcombine               # if i+4 > n, stop
        vmovupd   (%rsi,%rax,8), %ymm4
        vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd    %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        jmp     .Lloop4

# ---- combine the accumulators into a single scalar in %xmm0 ----
.Lcombine:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0     # ymm0 = 4 partial sums

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
        vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1[0] = s1+s3
        vaddsd  %xmm1, %xmm0, %xmm0     # xmm0[0] = total

# ---- scalar tail: remaining 0..3 elements ----
.Lscalar:
        cmpq    %rdi, %rax
        jae     .Ldone
        vmovsd    (%rsi,%rax,8), %xmm4
        vmulsd    (%rdx,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        incq    %rax
        jmp     .Lscalar

.Ldone:
        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
