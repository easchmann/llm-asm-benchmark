/*
 * double dot(long n, const double *x, const double *y);
 *
 * System V AMD64: rdi = n, rsi = x, rdx = y, result in xmm0.
 * Requires AVX (no AVX-512, no external calls).
 */

        .text
        .p2align 4
        .globl  dot
        .type   dot, @function
dot:
        /* accumulator YMM0..YMM3, scalar tail accumulator XMM7 */
        vxorpd  %xmm7, %xmm7, %xmm7
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %rdi, %rcx              /* rcx = n                   */
        xorl    %eax, %eax              /* rax = i (element index)   */

        /* ---- 32 elements per iteration: 4 independent YMM chains ---- */
        movq    %rcx, %r8
        shrq    $5, %r8                 /* n / 32                    */
        jz      .Lmid8

        .p2align 4
.Lloop32:
        vmovupd (%rsi,%rax,8),   %ymm4
        vmovupd (%rdx,%rax,8),   %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0

        vmovupd 32(%rsi,%rax,8), %ymm4
        vmovupd 32(%rdx,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1

        vmovupd 64(%rsi,%rax,8), %ymm4
        vmovupd 64(%rdx,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2

        vmovupd 96(%rsi,%rax,8), %ymm4
        vmovupd 96(%rdx,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm3, %ymm3

        addq    $32, %rax
        decq    %r8
        jnz     .Lloop32

        /* ---- 8 elements per iteration, 0..3 times ---- */
.Lmid8:
        movq    %rcx, %r8
        subq    %rax, %r8               /* remaining elements        */
.Lloop8:
        cmpq    $8, %r8
        jb      .Ltail
        vmovupd (%rsi,%rax,8), %ymm4
        vmovupd (%rdx,%rax,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        addq    $8, %rax
        subq    $8, %r8
        jmp     .Lloop8

        /* ---- final 0..7 elements, scalar ---- */
.Ltail:
        testq   %r8, %r8
        jz      .Lreduce
.Lloop1:
        vmovsd  (%rsi,%rax,8), %xmm4
        vmovsd  (%rdx,%rax,8), %xmm5
        vmulsd  %xmm5, %xmm4, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        incq    %rax
        decq    %r8
        jnz     .Lloop1

        /* ---- horizontal reduction: (acc0+acc1) + (acc2+acc3) ---- */
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm3   /* low128 + high128          */
        vaddpd  %xmm3, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1 = [high] duplicated  */
        vaddsd  %xmm1, %xmm0, %xmm0     /* finish the 2-lane sum     */
        vaddsd  %xmm7, %xmm0, %xmm0     /* scalar tail remainder     */

        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
