/* dot product: double dot(long n, const double *x, const double *y)
 * n   -> %rdi
 * x   -> %rsi
 * y   -> %rdx
 * ret -> %xmm0
 *
 * AVX (256-bit) implementation, unrolled 4x (16 doubles per iteration),
 * with a 4-wide vector tail and a scalar tail. No FMA / no AVX-512.
 */

    .text
    .globl  dot
    .type   dot, @function
    .p2align 4
dot:
    vxorpd      %xmm0, %xmm0, %xmm0     /* acc0 = 0 (zeroes full ymm0) */
    vxorpd      %xmm1, %xmm1, %xmm1     /* acc1 = 0 */
    vxorpd      %xmm2, %xmm2, %xmm2     /* acc2 = 0 */
    vxorpd      %xmm3, %xmm3, %xmm3     /* acc3 = 0 */

    movq        %rdi, %rax              /* remaining element count */
    xorl        %ecx, %ecx              /* element index */

    cmpq        $16, %rax
    jl          .Lreduce_accs

    .p2align 4
.Lloop16:
    vmovupd     (%rsi,%rcx,8), %ymm4
    vmovupd     32(%rsi,%rcx,8), %ymm5
    vmovupd     64(%rsi,%rcx,8), %ymm6
    vmovupd     96(%rsi,%rcx,8), %ymm7

    vmulpd      (%rdx,%rcx,8), %ymm4, %ymm4
    vmulpd      32(%rdx,%rcx,8), %ymm5, %ymm5
    vmulpd      64(%rdx,%rcx,8), %ymm6, %ymm6
    vmulpd      96(%rdx,%rcx,8), %ymm7, %ymm7

    vaddpd      %ymm4, %ymm0, %ymm0
    vaddpd      %ymm5, %ymm1, %ymm1
    vaddpd      %ymm6, %ymm2, %ymm2
    vaddpd      %ymm7, %ymm3, %ymm3

    addq        $16, %rcx
    subq        $16, %rax
    cmpq        $16, %rax
    jge         .Lloop16

.Lreduce_accs:
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0

    cmpq        $4, %rax
    jl          .Lhsum

    .p2align 4
.Lloop4:
    vmovupd     (%rsi,%rcx,8), %ymm4
    vmulpd      (%rdx,%rcx,8), %ymm4, %ymm4
    vaddpd      %ymm4, %ymm0, %ymm0
    addq        $4, %rcx
    subq        $4, %rax
    cmpq        $4, %rax
    jge         .Lloop4

.Lhsum:
    /* horizontal sum of ymm0 into xmm0 (scalar, low lane) */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    testq       %rax, %rax
    jle         .Ldone

    .p2align 4
.Lscalar:
    vmovsd      (%rsi,%rcx,8), %xmm1
    vmulsd      (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    addq        $1, %rcx
    subq        $1, %rax
    jnz         .Lscalar

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
