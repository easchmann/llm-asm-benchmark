    .text
    .globl  dot
    .type   dot, @function
# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns: xmm0
dot:
    # zero the four vector accumulators and the scalar tail accumulator
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %xmm5, %xmm5, %xmm5
    xorl    %eax, %eax                # i = 0

    # ---- Loop A: 16 elements per iteration, bound = n & -16 ----
    movq    %rdi, %rcx
    andq    $-16, %rcx
.LloopA:
    cmpq    %rcx, %rax
    jae     .LdoneA
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%rsi,%rax,8), %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd 64(%rsi,%rax,8), %ymm4
    vmulpd  64(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd 96(%rsi,%rax,8), %ymm4
    vmulpd  96(%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $16, %rax
    jmp     .LloopA
.LdoneA:

    # ---- Loop B: 4 elements per iteration, bound = n & -4 ----
    movq    %rdi, %rcx
    andq    $-4, %rcx
.LloopB:
    cmpq    %rcx, %rax
    jae     .LdoneB
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .LloopB
.LdoneB:

    # ---- Loop C: scalar tail, bound = n (0..3 elements) ----
    movq    %rdi, %rcx
.LloopC:
    cmpq    %rcx, %rax
    jae     .LdoneC
    vmovsd  (%rsi,%rax,8), %xmm4
    vmulsd  (%rdx,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    addq    $1, %rax
    jmp     .LloopC
.LdoneC:

    # ---- horizontal reduction ----
    vaddpd  %ymm1, %ymm0, %ymm0       # collapse 4 accumulators into ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1     # fold 256 -> 128
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1     # fold 128 -> 64
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0       # add scalar tail

    vzeroupper
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
