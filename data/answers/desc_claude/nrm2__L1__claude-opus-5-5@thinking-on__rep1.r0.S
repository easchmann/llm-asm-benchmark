    .text
    .globl  nrm2
    .type   nrm2, @function
# double nrm2(long n, const double *x)
#   rdi = n, rsi = x
#   returns sqrt(sum x[i]^2) in xmm0
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %eax, %eax

    # Main loop: 16 doubles per iteration, 4 independent accumulators
    movq    %rdi, %rcx
    andq    $-16, %rcx
    jz      .Lv4_setup
.Lloop16:
    vmovupd     (%rsi,%rax,8), %ymm4
    vmovupd   32(%rsi,%rax,8), %ymm5
    vmovupd   64(%rsi,%rax,8), %ymm6
    vmovupd   96(%rsi,%rax,8), %ymm7
    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Lv4_setup:
    # Remaining blocks of 4 doubles
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Lcombine
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Lcombine:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Scalar tail (0..3 elements)
    cmpq    %rdi, %rax
    jae     .Ldone
.Ltail:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
