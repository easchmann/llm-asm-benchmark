    .text
    .globl  dot
    .type   dot, @function

# double dot(long n, const double *x, const double *y)
#   rdi = n, rsi = x, rdx = y
#   returns x . y in xmm0
dot:
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1     # vector accumulator 1

    movq    %rdi, %rcx
    shrq    $3, %rcx                # rcx = n / 8
    je      .Lcheck4

    .p2align 4
.Lloop8:                            # process 8 elements per iteration
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm3
    vmulpd  32(%rdx), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %rdx
    decq    %rcx
    jne     .Lloop8

.Lcheck4:
    vaddpd  %ymm1, %ymm0, %ymm0     # combine the two accumulators

    testq   $4, %rdi                # is there a group of 4 left?
    je      .Lhsum
    vmovupd (%rsi), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx

.Lhsum:                             # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0     # [lo+hi elements]
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0     # scalar total

    andq    $3, %rdi                # 0..3 remaining elements
    je      .Ldone
.Ltail:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Ltail

.Ldone:
    vzeroupper
    ret

    .size   dot, . - dot
    .section .note.GNU-stack,"",@progbits
