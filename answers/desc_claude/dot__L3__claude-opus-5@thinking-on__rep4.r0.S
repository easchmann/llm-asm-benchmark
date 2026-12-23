/* call-id: 786864 */
/* double dot(long n, const double *x, const double *y)
 *   rdi = n, rsi = x, rdx = y, result in xmm0
 */

    .text
    .globl  dot
    .type   dot, @function
dot:
    /* zero the four vector accumulators (writing xmm zeroes full ymm) */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    movq    %rdi, %rcx              /* remaining element count */

    /* ---- main loop: 16 doubles per iteration ---- */
.Lloop16:
    cmpq    $16, %rcx
    jl      .Lchk4

    vmovupd   0(%rsi), %ymm4
    vmovupd  32(%rsi), %ymm5
    vmovupd  64(%rsi), %ymm6
    vmovupd  96(%rsi), %ymm7

    vmulpd    0(%rdx), %ymm4, %ymm4
    vmulpd   32(%rdx), %ymm5, %ymm5
    vmulpd   64(%rdx), %ymm6, %ymm6
    vmulpd   96(%rdx), %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rcx
    jmp     .Lloop16

    /* ---- 4 doubles per iteration ---- */
.Lchk4:
    cmpq    $4, %rcx
    jl      .Lreduce
.Lloop4:
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lloop4

    /* ---- horizontal reduction of the accumulators ---- */
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* ---- scalar tail (0..3 elements) ---- */
    testq   %rcx, %rcx
    je      .Ldone
.Lscalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
