        .text
        .globl  gesummv
        .type   gesummv, @function
/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * SysV AMD64: n=rdi, alpha=xmm0, beta=xmm1, A=rsi, B=rdx,
 *             tmp=rcx, x=r8, y=r9.
 */
gesummv:
        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & ~3 : vector trip bound */
        xorl    %r10d, %r10d            /* i = 0 */
        testq   %rdi, %rdi
        jle     .Ldone

.Lrow:
        vxorpd  %ymm2, %ymm2, %ymm2     /* acc for tmp[i] = sum A*x   */
        vxorpd  %ymm3, %ymm3, %ymm3     /* acc for y[i]  = sum B*x    */
        xorl    %r11d, %r11d            /* j = 0 */
        testq   %rax, %rax
        jz      .Lreduce

        .p2align 4
.Lvec:                                  /* j = 0 .. rax-1, step 4 (AVX) */
        vmovupd (%rsi,%r11,8), %ymm4    /* A[i][j..j+3] */
        vmovupd (%r8,%r11,8), %ymm5     /* x[j..j+3]    */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd (%rdx,%r11,8), %ymm4    /* B[i][j..j+3] */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    $4, %r11
        cmpq    %rax, %r11
        jb      .Lvec

.Lreduce:                               /* horizontal sum of ymm2 / ymm3 */
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3

.Ltail:                                 /* remaining columns j .. n-1 */
        cmpq    %rdi, %r11
        jge     .Lstore
        vmovsd  (%rsi,%r11,8), %xmm4
        vmulsd  (%r8,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  (%rdx,%r11,8), %xmm4
        vmulsd  (%r8,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        addq    $1, %r11
        jmp     .Ltail

.Lstore:
        vmovsd  %xmm2, (%rcx,%r10,8)    /* tmp[i] = result A*x        */
        vmulsd  %xmm2, %xmm0, %xmm2     /* alpha * tmp[i]             */
        vmulsd  %xmm3, %xmm1, %xmm3     /* beta  * (B*x sum)          */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r10,8)     /* y[i]                       */

        leaq    (%rsi,%rdi,8), %rsi     /* A += n  (next row)         */
        leaq    (%rdx,%rdi,8), %rdx     /* B += n                     */
        addq    $1, %r10
        cmpq    %rdi, %r10
        jl      .Lrow

.Ldone:
        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
