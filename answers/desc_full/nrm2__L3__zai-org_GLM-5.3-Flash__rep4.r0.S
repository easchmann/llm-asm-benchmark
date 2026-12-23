    .text
    .globl nrm2
    .type  nrm2, @function

# double nrm2(long n, const double *x)
# rdi = n, rsi = x  ->  xmm0 = sqrt(sum x[i]^2)
nrm2:
    # zero both vector accumulators
    vxorpd      %ymm0, %ymm0, %ymm0        # acc0
    vxorpd      %ymm1, %ymm1, %ymm1        # acc1

    # number of full 8-double blocks
    mov         %rdi, %rax
    shr         $3, %rax
    mov         %rax, %rcx
    test        %rax, %rax
    je          .Ltail

.Lloop8:
    vmovupd     0(%rsi), %ymm2
    vmulpd      %ymm2, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0

    vmovupd     32(%rsi), %ymm2
    vmulpd      %ymm2, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm1, %ymm1

    add         $64, %rsi
    dec         %rcx
    jnz         .Lloop8

.Ltail:
    # handle remaining n % 8 elements
    and         $7, %rdi
    je          .Ldone

.Ltailloop:
    vmovsd      (%rsi), %xmm2
    vmulsd      %xmm2, %xmm2, %xmm2
    vaddsd      %xmm2, %xmm0, %xmm0
    add         $8, %rsi
    dec         %rdi
    jnz         .Ltailloop

.Ldone:
    # combine accumulators: ymm1 into ymm0
    vaddpd      %ymm1, %ymm0, %ymm0

    # horizontal add of 4 doubles
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vpermilpd   $1, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    # sqrt
    vsqrtsd     %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
