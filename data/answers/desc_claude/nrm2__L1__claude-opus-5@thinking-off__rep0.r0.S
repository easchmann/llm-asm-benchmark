    .text
    .globl nrm2
    .type nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n, rsi = x
nrm2:
    vxorpd  %xmm0, %xmm0, %xmm0          # accumulator (scalar / low lane)
    testq   %rdi, %rdi
    jle     .Ldone_scalar

    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm4, %xmm4, %xmm4

    xorq    %rax, %rax                   # index i

    movq    %rdi, %rcx
    andq    $-16, %rcx                   # count rounded down to multiple of 16
    jz      .Lafter16

.Lloop16:
    vmovupd 0(%rsi,%rax,8), %ymm5
    vmovupd 32(%rsi,%rax,8), %ymm6
    vmovupd 64(%rsi,%rax,8), %ymm7
    vmovupd 96(%rsi,%rax,8), %ymm8
    vfmadd231pd %ymm5, %ymm5, %ymm1
    vfmadd231pd %ymm6, %ymm6, %ymm2
    vfmadd231pd %ymm7, %ymm7, %ymm3
    vfmadd231pd %ymm8, %ymm8, %ymm4
    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Lafter16:
    # combine the four 256-bit accumulators
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    # remaining full 4-element groups
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Lafter4

.Lloop4:
    vmovupd 0(%rsi,%rax,8), %ymm5
    vfmadd231pd %ymm5, %ymm5, %ymm1
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Lafter4:
    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm6
    vaddpd  %xmm6, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm6
    vaddsd  %xmm6, %xmm1, %xmm0

    # scalar tail
    cmpq    %rdi, %rax
    jae     .Ldone

.Ltail:
    vmovsd  0(%rsi,%rax,8), %xmm5
    vfmadd231sd %xmm5, %xmm5, %xmm0
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Ltail

.Ldone:
    vzeroupper
.Ldone_scalar:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
