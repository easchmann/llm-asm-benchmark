# double dot(long n, const double *x, const double *y)
# System V AMD64: n = rdi, x = rsi, y = rdx, return in xmm0
# Uses AVX (256-bit), no AVX-512, no calls.

    .text
    .globl dot
    .type dot, @function
dot:
    # ymm0 = 4-lane accumulator (0.0)
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %rdi, %rax              # rax = remaining count

    # ---- main unrolled loop: 16 doubles (4 x ymm) per iteration ----
    cmpq    $16, %rax
    jl      .Lvec4

.Lunroll:
    vmovupd   0(%rsi),  %ymm1
    vmovupd  32(%rsi),  %ymm2
    vmovupd  64(%rsi),  %ymm3
    vmovupd  96(%rsi),  %ymm4

    vmulpd    0(%rdx),  %ymm1, %ymm1
    vmulpd   32(%rdx),  %ymm2, %ymm2
    vmulpd   64(%rdx),  %ymm3, %ymm3
    vmulpd   96(%rdx),  %ymm4, %ymm4

    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vaddpd   %ymm3, %ymm0, %ymm0
    vaddpd   %ymm4, %ymm0, %ymm0

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rax
    cmpq    $16, %rax
    jge     .Lunroll

    # ---- vector loop: 4 doubles (1 x ymm) per iteration ----
.Lvec4:
    cmpq    $4, %rax
    jl      .Lscalar

.Lvec4_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  (%rdx), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lvec4_loop

    # ---- scalar remainder loop (0-3 doubles) ----
.Lscalar:
    vxorpd  %xmm1, %xmm1, %xmm1     # scalar accumulator
.Lscalar_loop:
    testq   %rax, %rax
    jz      .Lhsum
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rax
    jmp     .Lscalar_loop

    # ---- horizontal sum of the 4-lane accumulator + scalar remainder ----
.Lhsum:
    vextractf128 $1, %ymm0, %xmm2   # high 128 bits of accumulator
    vaddpd  %xmm2, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0     # both lanes = s0+s1+s2+s3
    vaddsd  %xmm1, %xmm0, %xmm0     # add scalar remainder

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
