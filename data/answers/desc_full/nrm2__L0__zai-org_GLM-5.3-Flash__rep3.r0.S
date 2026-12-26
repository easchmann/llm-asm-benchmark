# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]*x[i]) using AVX for the bulk and scalar for the tail.

    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd      %ymm0, %ymm0, %ymm0     # ymm0 = accumulator (4 doubles)

    mov         %rdi, %rcx
    shr         $2, %rcx                # rcx = number of 4-double vectors
    mov         %rdi, %r8
    and         $3, %r8                 # r8 = tail element count (n % 4)

    test        %rcx, %rcx
    je          .Ltail

.Lvec_loop:
    vmovupd     (%rsi), %ymm1
    vmulpd      %ymm1, %ymm1, %ymm1     # square the 4 elements
    vaddpd      %ymm1, %ymm0, %ymm0     # accumulate
    add         $32, %rsi
    dec         %rcx
    jne         .Lvec_loop

    # horizontal reduction of ymm0
    vextractf128 $1, %ymm0, %xmm1        # xmm1 = [c d]
    vaddpd      %xmm1, %xmm0, %xmm0     # xmm0 = [a+c, b+d]
    vpermilpd   $1, %xmm0, %xmm1        # xmm1 = [b+d, ...]
    vaddsd      %xmm1, %xmm0, %xmm0     # xmm0 = scalar sum

.Ltail:
    test        %r8, %r8
    je          .Ldone

.Ltail_loop:
    movsd       (%rsi), %xmm1
    mulsd       %xmm1, %xmm1            # x[i] * x[i]
    addsd       %xmm1, %xmm0            # accumulate
    add         $8, %rsi
    dec         %r8
    jne         .Ltail_loop

.Ldone:
    vsqrtsd     %xmm0, %xmm0, %xmm0     # sqrt(s)
    vzeroupper
    ret
    .size nrm2, .-nrm2
