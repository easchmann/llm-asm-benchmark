# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]^2).
# System V AMD64: n in rdi, x in rsi, result in xmm0.

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # xmm1/ymm1 : running accumulator
    vxorpd      %ymm1, %ymm1, %ymm1

    mov         %rdi, %rax
    mov         %rdi, %rcx
    and         $3, %rax                # rax = n % 4 (scalar tail count)
    shr         $2, %rcx                # rcx = n / 4 (vector block count)
    mov         %rsi, %rdx              # rdx = pointer into x

    test        %rcx, %rcx
    je          .Ltail

.Lloop:
    vmovupd     (%rdx), %ymm2
    vmulpd      %ymm2, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm1, %ymm1
    add         $32, %rdx
    dec         %rcx
    jne         .Lloop

.Ltail:
    # horizontal reduction of ymm1 -> xmm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1
    vunpckhpd   %xmm1, %xmm1, %xmm2     # xmm2 = high double of xmm1
    vaddsd      %xmm2, %xmm1, %xmm1

    # scalar tail elements
    test        %rax, %rax
    je          .Ldone
.Ltail_loop:
    vmovsd      (%rdx), %xmm3
    vmulsd      %xmm3, %xmm3, %xmm3
    vaddsd      %xmm3, %xmm1, %xmm1
    add         $8, %rdx
    dec         %rax
    jne         .Ltail_loop

.Ldone:
    vsqrtsd     %xmm1, %xmm1, %xmm0
    vzeroupper
    ret
    .size   nrm2, .-nrm2
