    .text
    .globl  dot
    .type   dot, @function

/* double dot(long n, const double *x, const double *y)
 *
 *   n      : %rdi
 *   x      : %rsi
 *   y      : %rdx
 *   return : %xmm0
 */
dot:
    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1       # accumulator 1
    movq    %rdi, %rcx                # rcx = remaining element count

    cmpq    $8, %rcx
    jl      .Lvec4

.Lloop8:                              # 8 elements per iteration
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rcx
    cmpq    $8, %rcx
    jge     .Lloop8

.Lvec4:                               # optional 4-element block
    cmpq    $4, %rcx
    jl      .Lreduce
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx

.Lreduce:                             # horizontal sum of accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rcx, %rcx                # 0..3 leftover elements
    jle     .Ldone
.Ltail:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rcx
    jne     .Ltail

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
