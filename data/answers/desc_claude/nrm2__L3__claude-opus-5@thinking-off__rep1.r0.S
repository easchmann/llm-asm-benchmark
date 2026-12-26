    .text
    .globl nrm2
    .type nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n, rsi = x
nrm2:
    vxorpd  %xmm0, %xmm0, %xmm0          # acc0 (also final result reg)
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    testq   %rdi, %rdi
    jle     .Ldone                       # n <= 0 -> 0.0 (defensive)

    xorq    %rax, %rax                   # index i = 0

    movq    %rdi, %rcx
    subq    $16, %rcx                    # rcx = n - 16
    js      .Ltail4_check                # fewer than 16 elements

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
    cmpq    %rcx, %rax
    jle     .Lloop16

.Ltail4_check:
    # combine the four ymm accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    movq    %rdi, %rcx
    subq    $4, %rcx                     # rcx = n - 4
    js      .Lreduce

.Lloop4:
    cmpq    %rcx, %rax
    jg      .Lreduce
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lloop4

.Lreduce:
    # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar:
    cmpq    %rdi, %rax
    jge     .Lsqrt
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lscalar

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0

.Ldone:
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
