    .text
    .globl nrm2
    .type nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n, rsi = x
nrm2:
    vxorpd      %xmm0, %xmm0, %xmm0        # accumulator (scalar / low lane)
    testq       %rdi, %rdi
    jle         .Lsqrt_scalar

    movq        %rdi, %rcx                 # remaining count
    xorq        %rax, %rax                 # index

    cmpq        $16, %rcx
    jb          .Ltail_setup

    # ---- 4 x 4-wide AVX accumulators ----
    vxorpd      %ymm1, %ymm1, %ymm1
    vxorpd      %ymm2, %ymm2, %ymm2
    vxorpd      %ymm3, %ymm3, %ymm3
    vxorpd      %ymm4, %ymm4, %ymm4

    movq        %rcx, %rdx
    andq        $-16, %rdx                 # number of elements in unrolled part

.Lloop16:
    vmovupd     (%rsi,%rax,8), %ymm5
    vmovupd     32(%rsi,%rax,8), %ymm6
    vmovupd     64(%rsi,%rax,8), %ymm7
    vmovupd     96(%rsi,%rax,8), %ymm8
    vmulpd      %ymm5, %ymm5, %ymm5
    vmulpd      %ymm6, %ymm6, %ymm6
    vmulpd      %ymm7, %ymm7, %ymm7
    vmulpd      %ymm8, %ymm8, %ymm8
    vaddpd      %ymm5, %ymm1, %ymm1
    vaddpd      %ymm6, %ymm2, %ymm2
    vaddpd      %ymm7, %ymm3, %ymm3
    vaddpd      %ymm8, %ymm4, %ymm4
    addq        $16, %rax
    cmpq        %rdx, %rax
    jb          .Lloop16

    # combine the four accumulators
    vaddpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm4, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1        # 2 doubles
    vunpckhpd   %xmm1, %xmm1, %xmm2
    vaddsd      %xmm2, %xmm1, %xmm0        # scalar partial sum

    subq        %rdx, %rcx                 # remaining elements

.Ltail_setup:
    # ---- 4-wide tail ----
    cmpq        $4, %rcx
    jb          .Ltail2
    movq        %rcx, %rdx
    andq        $-4, %rdx
    addq        %rax, %rdx                 # end index for 4-wide part
    vxorpd      %ymm1, %ymm1, %ymm1
.Lloop4:
    vmovupd     (%rsi,%rax,8), %ymm5
    vmulpd      %ymm5, %ymm5, %ymm5
    vaddpd      %ymm5, %ymm1, %ymm1
    addq        $4, %rax
    cmpq        %rdx, %rax
    jb          .Lloop4
    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1
    vunpckhpd   %xmm1, %xmm1, %xmm2
    vaddsd      %xmm2, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    movq        %rcx, %rdx
    andq        $3, %rcx                   # remaining after 4-wide

.Ltail2:
    cmpq        $2, %rcx
    jb          .Ltail1
    vmovupd     (%rsi,%rax,8), %xmm1
    vmulpd      %xmm1, %xmm1, %xmm1
    vunpckhpd   %xmm1, %xmm1, %xmm2
    vaddsd      %xmm2, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    addq        $2, %rax
    subq        $2, %rcx

.Ltail1:
    testq       %rcx, %rcx
    je          .Lsqrt_scalar
    vmovsd      (%rsi,%rax,8), %xmm1
    vmulsd      %xmm1, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

.Lsqrt_scalar:
    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
