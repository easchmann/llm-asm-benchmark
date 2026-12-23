    .text
    .globl nrm2
    .type nrm2, @function
    .p2align 4

/* double nrm2(long n, const double *x)
 *   rdi = n
 *   rsi = x
 *   returns sqrt(sum(x[i] * x[i])) in xmm0
 */
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Process 16 doubles per iteration. */
    movq    %rdi, %rax
    shrq    $4, %rax
    je      .Lremaining_vectors

    .p2align 4
.Lloop16:
    vmovupd   (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm5
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm6
    vmulpd  %ymm6, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm7
    vmulpd  %ymm7, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi
    decq    %rax
    jne     .Lloop16

.Lremaining_vectors:
    /* Process up to three remaining groups of four doubles. */
    movq    %rdi, %rcx
    andl    $15, %ecx
    shrl    $2, %ecx
    je      .Lreduce_vectors

    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rsi
    decq    %rcx
    jne     .Lloop4

.Lreduce_vectors:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* Process the final zero to three scalar elements. */
    movq    %rdi, %rdx
    andl    $3, %edx
    je      .Lfinish

.Lscalar_loop:
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    addq    $8, %rsi
    decq    %rdx
    jne     .Lscalar_loop

.Lfinish:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
