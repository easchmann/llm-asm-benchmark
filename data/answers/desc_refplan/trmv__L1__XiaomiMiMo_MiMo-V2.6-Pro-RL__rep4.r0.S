/*
 * void trmv(long n, const double *L, const double *x, double *y);
 *
 *   L : n x n matrix, row major, element (i,j) at L[i*n + j].
 *       Only the lower triangle j <= i is part of the matrix;
 *       entries with j > i are never read.
 *   x : n doubles
 *   y : n doubles (output only)
 *
 *   y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * System V AMD64: n = rdi, L = rsi, x = rdx, y = rcx.
 * Only caller saved registers are used, nothing is stored on the stack
 * and no other function is called.
 */

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        xorq    %r8, %r8              /* r8 = i = 0 */

.Lrow:
        leaq    1(%r8), %r10          /* r10 = i+1 = # of valid entries */
        movq    %r10, %r11
        andq    $-16, %r11            /* end of the 16-wide vector loop */
        movq    %r10, %rax
        andq    $-4, %rax             /* end of the 4-wide vector loop  */

        vxorpd  %ymm0, %ymm0, %ymm0   /* four partial sums of the row   */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        xorq    %r9, %r9              /* r9 = j = 0 */
        cmpq    %r11, %r9
        jae     .Lvec4

        .p2align 4
.Lvec16:
        vmovupd  (%rsi,%r9,8),    %ymm4
        vmovupd  32(%rsi,%r9,8),  %ymm5
        vmovupd  64(%rsi,%r9,8),  %ymm6
        vmovupd  96(%rsi,%r9,8),  %ymm7
        vmovupd  (%rdx,%r9,8),    %ymm8
        vmovupd  32(%rdx,%r9,8),  %ymm9
        vmovupd  64(%rdx,%r9,8),  %ymm10
        vmovupd  96(%rdx,%r9,8),  %ymm11

        vmulpd   %ymm8,  %ymm4, %ymm4
        vmulpd   %ymm9,  %ymm5, %ymm5
        vmulpd   %ymm10, %ymm6, %ymm6
        vmulpd   %ymm11, %ymm7, %ymm7

        vaddpd   %ymm4, %ymm0, %ymm0
        vaddpd   %ymm5, %ymm1, %ymm1
        vaddpd   %ymm6, %ymm2, %ymm2
        vaddpd   %ymm7, %ymm3, %ymm3

        addq    $16, %r9
        cmpq    %r11, %r9
        jb      .Lvec16

        .p2align 4
.Lvec4:
        cmpq    %rax, %r9
        jae     .Lreduce
        vmovupd  (%rsi,%r9,8),  %ymm4
        vmovupd  (%rdx,%r9,8),  %ymm5
        vmulpd   %ymm5, %ymm4, %ymm4
        vaddpd   %ymm4, %ymm0, %ymm0
        addq    $4, %r9
        cmpq    %rax, %r9
        jb      .Lvec4

.Lreduce:
        vaddpd   %ymm1, %ymm0, %ymm0      /* sum the four partials     */
        vaddpd   %ymm2, %ymm0, %ymm0
        vaddpd   %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd   %xmm1, %xmm0, %xmm0      /* [a0+a2, a1+a3]            */
        vhaddpd  %xmm0, %xmm0, %xmm0      /* xmm0[0] = full sum        */

        cmpq    %r10, %r9                 /* scalar tail, j <= i       */
        jae     .Lstore
        .p2align 4
.Lscalar:
        vmovsd   (%rsi,%r9,8), %xmm1
        vmulsd   (%rdx,%r9,8), %xmm1, %xmm1
        vaddsd   %xmm1, %xmm0, %xmm0
        incq    %r9
        cmpq    %r10, %r9
        jb      .Lscalar

.Lstore:
        vmovsd   %xmm0, (%rcx,%r8,8)      /* y[i] = sum                */
        leaq     (%rsi,%rdi,8), %rsi      /* rsi -> next row of L      */
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Lrow

        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
