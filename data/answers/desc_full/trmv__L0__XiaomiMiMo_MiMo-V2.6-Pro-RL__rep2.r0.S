/*
 *  trmv(long n, const double *L, const double *x, double *y)
 *
 *      for (i = 0; i < n; i++) {
 *          y[i] = 0.0;
 *          for (j = 0; j <= i; j++)
 *              y[i] += L[i*n + j] * x[j];
 *      }
 *
 *  System V AMD64:  rdi = n, rsi = L, rdx = x, rcx = y
 *  L is row-major n x n, only j <= i of row i is used.
 *
 *  Implementation: every output element is a dot product of the prefix of
 *  one row of L with the same prefix of x.  Each row is accumulated with
 *  four independent 256-bit partial sums (4 doubles each) so that the
 *  multiply/add units stay saturated, remainder elements are handled by a
 *  4-wide loop and scalar cleanup.  Only SSE2/AVX/AVX2 instructions are used.
 */

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        testq   %rdi, %rdi
        jle     .Ldone

        movq    %rdi, %r8
        shlq    $3, %r8                 /* r8 = 8*n : row stride of L          */
        movq    $1, %r10                /* r10 = i+1 : elements in this row    */

        .p2align 4
.Lrow:
        vxorps  %xmm0, %xmm0, %xmm0     /* 4 partial sums                      */
        vxorps  %xmm1, %xmm1, %xmm1
        vxorps  %xmm2, %xmm2, %xmm2
        vxorps  %xmm3, %xmm3, %xmm3
        vxorps  %xmm6, %xmm6, %xmm6     /* scalar tail accumulator             */
        xorl    %r11d, %r11d            /* j = 0                               */
        movq    %r10, %rax
        shrq    $4, %rax                /* # of 16 element blocks              */
        testq   %rax, %rax
        je      .Ltail

        .p2align 4
.Lblk:                                  /* 16 elements per iteration           */
        vmovupd  0(%rdx,%r11,8), %ymm4  /* x[j..j+3]                           */
        vmovupd  0(%rsi,%r11,8), %ymm5  /* L[i,j..j+3]                         */
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rdx,%r11,8), %ymm4
        vmovupd 32(%rsi,%r11,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rdx,%r11,8), %ymm4
        vmovupd 64(%rsi,%r11,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rdx,%r11,8), %ymm4
        vmovupd 96(%rsi,%r11,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $16, %r11
        decq    %rax
        jnz     .Lblk

.Ltail:
        cmpq    %r10, %r11
        jae     .Lred
        movq    %r10, %rax
        subq    %r11, %rax              /* remaining elements (< 16)           */
        shrq    $2, %rax                /* # of 4-wide blocks                  */
        testq   %rax, %rax
        je      .Lscal

        .p2align 4
.Lv4:
        vmovupd (%rdx,%r11,8), %ymm4
        vmovupd (%rsi,%r11,8), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $4, %r11
        decq    %rax
        jnz     .Lv4

.Lscal:                                 /* at most 3 scalar elements           */
        cmpq    %r10, %r11
        jae     .Lred
.Ls1:
        vmovsd  (%rdx,%r11,8), %xmm4
        vmulsd  (%rsi,%r11,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        addq    $1, %r11
        cmpq    %r10, %r11
        jb      .Ls1

.Lred:                                  /* horizontal sum of all partials      */
        vaddpd      %ymm1, %ymm0, %ymm0
        vaddpd      %ymm3, %ymm2, %ymm2
        vaddpd      %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0 /* [s0+s2 , s1+s3]                     */
        vunpckhpd   %xmm0, %xmm0, %xmm1 /* [s1+s3 , s1+s3]                     */
        vaddsd      %xmm1, %xmm0, %xmm0 /* s0+s1+s2+s3                         */
        vaddsd      %xmm6, %xmm0, %xmm0 /* add scalar tail                     */
        vmovsd      %xmm0, (%rcx)

        addq    $8, %rcx                /* next y element                      */
        addq    %r8, %rsi               /* next row of L                       */
        addq    $1, %r10                /* row length grows by one             */
        decq    %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
