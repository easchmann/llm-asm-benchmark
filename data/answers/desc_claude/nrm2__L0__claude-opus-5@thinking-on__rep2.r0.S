/* nrm2: double nrm2(long n, const double *x)
 *   returns sqrt(sum_{i<n} x[i]*x[i])
 *
 * System V AMD64:  rdi = n, rsi = x, result in xmm0
 * Uses AVX/AVX2 only (no FMA, no AVX-512).
 */

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    vxorpd      %xmm0, %xmm0, %xmm0     /* accumulator 0 */
    vxorpd      %xmm1, %xmm1, %xmm1     /* accumulator 1 */
    vxorpd      %xmm2, %xmm2, %xmm2     /* accumulator 2 */
    vxorpd      %xmm3, %xmm3, %xmm3     /* accumulator 3 */
    xorl        %eax, %eax              /* i = 0 */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq        %rdi, %rcx
    subq        $16, %rcx               /* rcx = n - 16 */
    jb          .Lred16                 /* n < 16 -> skip */

    .p2align 4
.Lloop16:
    vmovupd     (%rsi,%rax,8),   %ymm4
    vmovupd     32(%rsi,%rax,8), %ymm5
    vmovupd     64(%rsi,%rax,8), %ymm6
    vmovupd     96(%rsi,%rax,8), %ymm7

    vmulpd      %ymm4, %ymm4, %ymm4
    vmulpd      %ymm5, %ymm5, %ymm5
    vmulpd      %ymm6, %ymm6, %ymm6
    vmulpd      %ymm7, %ymm7, %ymm7

    vaddpd      %ymm4, %ymm0, %ymm0
    vaddpd      %ymm5, %ymm1, %ymm1
    vaddpd      %ymm6, %ymm2, %ymm2
    vaddpd      %ymm7, %ymm3, %ymm3

    addq        $16, %rax
    cmpq        %rcx, %rax
    jbe         .Lloop16

.Lred16:
    /* fold the four 256-bit accumulators into ymm0 */
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0

    /* ---- 4 doubles per iteration ---- */
    movq        %rdi, %rcx
    subq        $4, %rcx                /* rcx = n - 4 */
    jb          .Lred4                  /* fewer than 4 left in total */
    cmpq        %rcx, %rax
    ja          .Lred4

    .p2align 4
.Lloop4:
    vmovupd     (%rsi,%rax,8), %ymm4
    vmulpd      %ymm4, %ymm4, %ymm4
    vaddpd      %ymm4, %ymm0, %ymm0
    addq        $4, %rax
    cmpq        %rcx, %rax
    jbe         .Lloop4

.Lred4:
    /* horizontal reduction of ymm0 -> xmm0 (scalar) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    /* ---- scalar tail ---- */
    cmpq        %rdi, %rax
    jae         .Ldone

    .p2align 4
.Lloop1:
    vmovsd      (%rsi,%rax,8), %xmm4
    vmulsd      %xmm4, %xmm4, %xmm4
    vaddsd      %xmm4, %xmm0, %xmm0
    addq        $1, %rax
    cmpq        %rdi, %rax
    jb          .Lloop1

.Ldone:
    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
