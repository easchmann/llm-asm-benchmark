/* call-id: 173192 */
/* double dot(long n, const double *x, const double *y)
 *   n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 *
 * AVX (no FMA, no AVX-512) implementation:
 *   - main loop: 16 doubles / iteration, 4 independent ymm accumulators
 *   - then 4 doubles / iteration
 *   - then scalar tail
 */

    .text
    .globl  dot
    .type   dot, @function
    .p2align 4
dot:
    vxorpd  %xmm0, %xmm0, %xmm0        /* acc0 = 0 (also zeroes upper ymm) */
    test    %rdi, %rdi
    jle     .Ldone                     /* defensive: n <= 0 -> 0.0 */

    vxorpd  %xmm1, %xmm1, %xmm1        /* acc1 */
    vxorpd  %xmm2, %xmm2, %xmm2        /* acc2 */
    vxorpd  %xmm3, %xmm3, %xmm3        /* acc3 */

    xorl    %eax, %eax                 /* i = 0 */

    movq    %rdi, %rcx
    andq    $-16, %rcx                 /* n rounded down to multiple of 16 */
    testq   %rcx, %rcx
    je      .Lafter16

    .p2align 4
.Lloop16:
    vmovupd   (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7

    vmulpd    (%rdx,%rax,8), %ymm4, %ymm4
    vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %rcx, %rax
    jb      .Lloop16

.Lafter16:
    /* fold the four accumulators into ymm0 */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* remaining full vectors of 4 */
    movq    %rdi, %rcx
    andq    $-4, %rcx
    cmpq    %rcx, %rax
    jae     .Lhoriz

    .p2align 4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop4

.Lhoriz:
    /* horizontal sum of ymm0 into xmm0 (scalar) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail (at most 3 elements) */
    cmpq    %rdi, %rax
    jae     .Ldone

    .p2align 4
.Lsloop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lsloop

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
