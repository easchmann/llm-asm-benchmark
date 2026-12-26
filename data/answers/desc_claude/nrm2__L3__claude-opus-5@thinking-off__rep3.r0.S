    .text
    .globl nrm2
    .type nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n, rsi = x
# Returns sqrt(sum x[i]^2) in xmm0.
nrm2:
    vxorpd  %xmm0, %xmm0, %xmm0        # accumulator (scalar/low lanes)
    testq   %rdi, %rdi
    jle     .Ldone_scalar

    vxorpd  %ymm1, %ymm1, %ymm1        # acc0
    vxorpd  %ymm2, %ymm2, %ymm2        # acc1
    vxorpd  %ymm3, %ymm3, %ymm3        # acc2
    vxorpd  %ymm4, %ymm4, %ymm4        # acc3

    xorq    %rax, %rax                 # index

    movq    %rdi, %rcx
    subq    $16, %rcx                  # rcx = n - 16
    js      .Ltail4_check

.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm5
    vmovupd 32(%rsi,%rax,8), %ymm6
    vmovupd 64(%rsi,%rax,8), %ymm7
    vmovupd 96(%rsi,%rax,8), %ymm8

    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vmulpd  %ymm8, %ymm8, %ymm8

    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4

    addq    $16, %rax
    cmpq    %rcx, %rax
    jle     .Lloop16

.Ltail4_check:
    # combine the four accumulators
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    movq    %rdi, %rcx
    subq    $4, %rcx                   # rcx = n - 4
    js      .Lreduce

.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .Lloop4

.Lreduce:
    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm0

.Ltail1:
    cmpq    %rdi, %rax
    jge     .Ldone

.Lloop1:
    vmovsd  (%rsi,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop1

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.Ldone_scalar:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
