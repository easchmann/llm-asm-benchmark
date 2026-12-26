    .text
    .globl  dot
    .type   dot, @function

/* double dot(long n, const double *x, const double *y)
 *   rdi = n, rsi = x, rdx = y
 */
dot:
    vxorpd      %xmm0, %xmm0, %xmm0        /* scalar/final accumulator */
    testq       %rdi, %rdi
    jle         .Ldone                     /* defensive: n <= 0 -> 0.0 */

    xorq        %rax, %rax                 /* i = 0 */

    vxorpd      %ymm1, %ymm1, %ymm1        /* acc0 */
    vxorpd      %ymm2, %ymm2, %ymm2        /* acc1 */
    vxorpd      %ymm3, %ymm3, %ymm3        /* acc2 */
    vxorpd      %ymm4, %ymm4, %ymm4        /* acc3 */

    /* ---- main loop: 16 doubles per iteration ---- */
    movq        %rdi, %rcx
    andq        $-16, %rcx                 /* rcx = n & ~15 */
    jz          .Lafter16

.Lloop16:
    vmovupd     (%rsi,%rax,8), %ymm5
    vmovupd     32(%rsi,%rax,8), %ymm6
    vmovupd     64(%rsi,%rax,8), %ymm7
    vmovupd     96(%rsi,%rax,8), %ymm8

    vmulpd      (%rdx,%rax,8), %ymm5, %ymm5
    vmulpd      32(%rdx,%rax,8), %ymm6, %ymm6
    vmulpd      64(%rdx,%rax,8), %ymm7, %ymm7
    vmulpd      96(%rdx,%rax,8), %ymm8, %ymm8

    vaddpd      %ymm5, %ymm1, %ymm1
    vaddpd      %ymm6, %ymm2, %ymm2
    vaddpd      %ymm7, %ymm3, %ymm3
    vaddpd      %ymm8, %ymm4, %ymm4

    addq        $16, %rax
    cmpq        %rcx, %rax
    jb          .Lloop16

.Lafter16:
    /* ---- 4-double loop ---- */
    movq        %rdi, %rcx
    andq        $-4, %rcx                  /* rcx = n & ~3 */
    cmpq        %rcx, %rax
    jae         .Lreduce

.Lloop4:
    vmovupd     (%rsi,%rax,8), %ymm5
    vmulpd      (%rdx,%rax,8), %ymm5, %ymm5
    vaddpd      %ymm5, %ymm1, %ymm1
    addq        $4, %rax
    cmpq        %rcx, %rax
    jb          .Lloop4

.Lreduce:
    /* combine the four 256-bit accumulators */
    vaddpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm4, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1

    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1        /* [a0+a2, a1+a3] */
    vunpckhpd   %xmm1, %xmm1, %xmm2
    vaddsd      %xmm2, %xmm1, %xmm0        /* horizontal sum -> xmm0 */

    /* ---- scalar tail ---- */
    cmpq        %rdi, %rax
    jae         .Ldone

.Lloop1:
    vmovsd      (%rsi,%rax,8), %xmm1
    vmulsd      (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    addq        $1, %rax
    cmpq        %rdi, %rax
    jb          .Lloop1

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
