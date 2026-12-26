#  double nrm2(long n, const double *x)
#      double s = 0.0;
#      for (long i = 0; i < n; i++) s += x[i] * x[i];
#      return sqrt(s);
#
# System V AMD64:  n -> %rdi (long),  x -> %rsi (const double *)
#                  result -> %xmm0 (double)
# Only SSE2/AVX class instructions are used; no calls, no stack frame needed.

    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4

nrm2:
    # four independent accumulators (16 doubles per iteration)
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    movq    %rdi, %rcx
    andq    $-16, %rcx              # rcx = (n / 16) * 16, elements handled vectorised
    xorl    %eax, %eax              # i = 0
    testq   %rcx, %rcx
    jz      .Lreduce

    .p2align 4
.Lloop16:
    vmovupd   (%rsi,%rax,8), %ymm4  # unaligned loads: x has no alignment promise
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4     # squares
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0     # accumulate
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Lreduce:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0             # 4 partial sums
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0             # 2 partial sums
    vmovshdup %xmm0, %xmm1                  # xmm1[0] = xmm0[1]
    vaddsd  %xmm1, %xmm0, %xmm0             # s in the low lane of %xmm0

    # tail: n % 16 elements, accumulated in scalar order
    movq    %rcx, %rax
    cmpq    %rdi, %rax
    jae     .Lsqrt

    .p2align 4
.Ltail:
    vmovsd   (%rsi,%rax,8), %xmm1
    vmulsd   %xmm1, %xmm1, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
