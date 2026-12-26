# nrm2 — Euclidean norm of a double vector.
#
#   double nrm2(long n, const double *x)
#
# System V AMD64: n in %rdi, x in %rsi, result returned in %xmm0.
# Leaf function: no stack frame, no calls, only caller-saved registers.
# Requires AVX (all encodings are VEX 256/128-bit; allowed per spec).

    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4
nrm2:
    # ---------------------------------------------------------------
    # Setup:
    #   %rax = i (element index) = 0
    #   %rcx = B16 = n & -16   (bound of the 16-wide main loop)
    #   %rdx = B4  = n & -4    (bound of the 4-wide remainder loop)
    #   %rdi = n               (bound of the scalar tail loop; unchanged)
    #   %ymm0..%ymm3 = four independent accumulators = +0.0
    # ---------------------------------------------------------------
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    movq    %rdi, %rcx
    andq    $-16, %rcx
    movq    %rdi, %rdx
    andq    $-4,  %rdx

    # ---------------------------------------------------------------
    # Main loop: 16 elements per iteration, 4 load/square/add chains.
    # Processes [0, B16).  rcx is a multiple of 16 and rax steps by 16
    # from 0, so rax hits rcx exactly — no tail overhang possible.
    # ---------------------------------------------------------------
    cmpq    %rcx, %rax
    jae     .Lmain_done
    .p2align 4
.Lmain_loop:
    vmovupd   0(%rsi,%rax,8), %ymm4     # x[i+0 .. i+3]
    vmovupd  32(%rsi,%rax,8), %ymm5     # x[i+4 .. i+7]
    vmovupd  64(%rsi,%rax,8), %ymm6     # x[i+8 .. i+11]
    vmovupd  96(%rsi,%rax,8), %ymm7     # x[i+12 .. i+15]
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0         # four independent chains
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lmain_loop
.Lmain_done:

    # ---------------------------------------------------------------
    # 4-wide remainder loop: processes [B16, B4), 0..3 iterations.
    # Also handles 4 <= n <= 15 on its own.  rax is a multiple of 4
    # here, rdx is a multiple of 4, so it hits the bound exactly.
    # ---------------------------------------------------------------
    cmpq    %rdx, %rax
    jae     .Lrem4_done
    .p2align 4
.Lrem4_loop:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lrem4_loop
.Lrem4_done:

    # ---------------------------------------------------------------
    # Horizontal reduction of the four 4-lane accumulators:
    #   ymm0 = (ymm0+ymm1) + (ymm2+ymm3)         -> 4 partial sums
    #   xmm0 = lo128(ymm0) + hi128(ymm0)         -> 2 partial sums
    #   xmm0 = lo64 + hi64 (scalar)              -> total for [0, B4)
    # ---------------------------------------------------------------
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # ---------------------------------------------------------------
    # Scalar tail: processes [B4, n), 0..3 iterations.
    # Also handles n = 1, 2, 3 entirely.
    # ---------------------------------------------------------------
    cmpq    %rdi, %rax
    jae     .Ltail_done
    .p2align 4
.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Ltail_loop
.Ltail_done:

    # ---------------------------------------------------------------
    # result = sqrt(sum of squares); return in %xmm0.
    # vzeroupper clears ymm upper bits (xmm0 low 128 bits preserved)
    # so the caller pays no AVX->SSE transition penalty.
    # ---------------------------------------------------------------
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
