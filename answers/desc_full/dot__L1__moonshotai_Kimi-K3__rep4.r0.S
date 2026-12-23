    .text
    .globl  dot
    .type   dot, @function
# double dot(long n /* rdi */, const double *x /* rsi */, const double *y /* rdx */)
dot:
    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator 0 = 0
    vxorpd  %ymm1, %ymm1, %ymm1       # accumulator 1 = 0
    vxorpd  %ymm2, %ymm2, %ymm2       # accumulator 2 = 0
    vxorpd  %ymm3, %ymm3, %ymm3       # accumulator 3 = 0
    xorq    %rax, %rax                # i = 0

    movq    %rdi, %rcx
    andq    $-16, %rcx                # rcx = n rounded down to a multiple of 16
    je      .Lsetup4                  # n < 16: skip the 16-wide main loop

    .p2align 4
.Lloop16:                             # process 16 elements per iteration
    vmovupd  (%rsi,%rax,8), %ymm4
    vmovupd  (%rdx,%rax,8), %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0

    vmovupd  32(%rsi,%rax,8), %ymm5
    vmovupd  32(%rdx,%rax,8), %ymm6
    vmulpd   %ymm6, %ymm5, %ymm5
    vaddpd   %ymm5, %ymm1, %ymm1

    vmovupd  64(%rsi,%rax,8), %ymm6
    vmovupd  64(%rdx,%rax,8), %ymm7
    vmulpd   %ymm7, %ymm6, %ymm6
    vaddpd   %ymm6, %ymm2, %ymm2

    vmovupd  96(%rsi,%rax,8), %ymm7
    vmovupd  96(%rdx,%rax,8), %ymm8
    vmulpd   %ymm8, %ymm7, %ymm7
    vaddpd   %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

    vaddpd  %ymm1, %ymm0, %ymm0       # fold the four accumulators into ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Lsetup4:
    movq    %rdi, %rcx
    andq    $-4, %rcx                 # rcx = n rounded down to a multiple of 4
    cmpq    %rcx, %rax
    jae     .Lhsum

    .p2align 4
.Lloop4:                              # process 4 elements per iteration
    vmovupd  (%rsi,%rax,8), %ymm4
    vmovupd  (%rdx,%rax,8), %ymm5
    vmulpd   %ymm5, %ymm4, %ymm4
    vaddpd   %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Lhsum:                               # horizontal sum of ymm0 -> low 64 bits of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd   %xmm1, %xmm0, %xmm0

    cmpq    %rdi, %rax                # remaining 0..3 elements?
    jae     .Ldone

    .p2align 4
.Ltail:                               # scalar epilogue
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
