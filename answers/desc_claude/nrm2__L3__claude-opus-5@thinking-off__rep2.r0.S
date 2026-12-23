    .text
    .globl nrm2
    .type nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n, rsi = x
nrm2:
    vxorpd  %xmm0, %xmm0, %xmm0          # accumulator 0 (scalar/low)
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    movq    %rdi, %rcx                   # remaining count
    xorq    %rax, %rax                   # index

    # ---- main loop: 16 doubles per iteration ----
    movq    %rcx, %rdx
    subq    $16, %rdx
    js      .Ltail8
.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    subq    $16, %rcx
    movq    %rcx, %rdx
    subq    $16, %rdx
    jns     .Lloop16

.Ltail8:
    cmpq    $8, %rcx
    jl      .Ltail4
    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $8, %rax
    subq    $8, %rcx

.Ltail4:
    cmpq    $4, %rcx
    jl      .Lreduce
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $4, %rax
    subq    $4, %rcx

.Lreduce:
    # combine the four ymm accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # ---- scalar remainder (0..3 elements) ----
    testq   %rcx, %rcx
    jle     .Lfinish
.Lscalar:
    vmovsd  (%rsi,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    subq    $1, %rcx
    jnz     .Lscalar

.Lfinish:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
