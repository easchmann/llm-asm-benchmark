/* call-id: 074546 */
/* double dot(long n, const double *x, const double *y)
 *   n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 *
 * AVX (256-bit) implementation, 4 independent accumulators,
 * 16 doubles per main-loop iteration, then 4-wide and scalar tails.
 */

        .text
        .globl  dot
        .type   dot, @function
        .align  16
dot:
        vxorpd  %xmm0, %xmm0, %xmm0         /* acc0 */
        vxorpd  %xmm1, %xmm1, %xmm1         /* acc1 */
        vxorpd  %xmm2, %xmm2, %xmm2         /* acc2 */
        vxorpd  %xmm3, %xmm3, %xmm3         /* acc3 */
        xorq    %rax, %rax                  /* i = 0 */

        testq   %rdi, %rdi
        jle     .Lreduce                    /* defensive: n <= 0 -> 0.0 */

        movq    %rdi, %rcx
        andq    $-16, %rcx                  /* n16 = n & ~15 */
        jz      .Lrem4

        .align  16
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

.Lrem4:
        movq    %rdi, %rcx
        andq    $-4, %rcx                   /* n4 = n & ~3 */
        cmpq    %rcx, %rax
        jae     .Lreduce

        .align  16
.Lloop4:
        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lloop4

.Lreduce:
        /* acc0 += acc1 ; acc2 += acc3 ; acc0 += acc2 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        /* horizontal sum of ymm0 -> xmm0[0] */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0

        /* scalar tail: i .. n-1 */
        cmpq    %rdi, %rax
        jae     .Ldone

        .align  16
.Lloop1:
        vmovsd  (%rsi,%rax,8), %xmm4
        vmulsd  (%rdx,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $1, %rax
        cmpq    %rdi, %rax
        jb      .Lloop1

.Ldone:
        vzeroupper
        ret

        .size   dot, .-dot
        .section .note.GNU-stack,"",@progbits
