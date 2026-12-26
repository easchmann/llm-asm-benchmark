# double dot(long n, const double *x, const double *y)
# System V AMD64: n in %rdi, x in %rsi, y in %rdx, result in %xmm0
# Uses AVX (256-bit) for the main loop, scalar double for the tail.

    .text
    .globl dot
    .type dot, @function
dot:
    # accumulators
    vxorpd  %ymm0, %ymm0, %ymm0        # acc0
    vxorpd  %ymm3, %ymm3, %ymm3        # acc1

    # main loop: 8 doubles per iteration (two 4-lane vectors)
.Lloop8:
    cmp     $8, %rdi
    jb      .Lloop4
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmulpd  (%rdx), %ymm1, %ymm1
    vmulpd  32(%rdx), %ymm2, %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm3, %ymm3
    add     $64, %rsi
    add     $64, %rdx
    sub     $8, %rdi
    jmp     .Lloop8

    # middle loop: 4 doubles per iteration
.Lloop4:
    cmp     $4, %rdi
    jb      .Ltail
    vmovupd (%rsi), %ymm1
    vmulpd  (%rdx), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi
    jmp     .Lloop8

    # tail: one double at a time
.Ltail:
    test    %rdi, %rdi
    je      .Lreduce
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jmp     .Ltail

    # horizontal sum: combine accumulators, then reduce ymm0 -> scalar
.Lreduce:
    vaddpd      %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vpermilpd   $1, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    vzeroupper
    ret

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
