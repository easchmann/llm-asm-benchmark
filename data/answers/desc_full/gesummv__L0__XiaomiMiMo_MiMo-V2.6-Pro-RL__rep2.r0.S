/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI argument registers:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta
 *   rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
 *
 * A and B are row-major n x n matrices (element (i,j) at i*n + j).
 * tmp is scratch, y is output.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        /* replicate alpha and beta in ymm14 / ymm15            */
        vbroadcastsd %xmm0, %ymm14          /* ymm14 = alpha   */
        vbroadcastsd %xmm1, %ymm15          /* ymm15 = beta    */

        movq    %rdi, %rax                  /* rows remaining  */
        testq   %rax, %rax
        jle     .Ldone

        .p2align 4
.Lrow:
        /* rsi = &A[i][0], rdx = &B[i][0]                       */

        /* accumulators for row i of A (groups of 4 lanes)      */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        /* accumulators for row i of B                          */
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        xorq    %r10, %r10                  /* byte offset j*8 */
        movq    %rdi, %r11                  /* elements left   */

        cmpq    $16, %r11
        jb      .Lfold

        .p2align 4
.Lvec:
        /* x[j .. j+15] in ymm8..ymm11                          */
        vmovupd (%r8,%r10),         %ymm8
        vmovupd 32(%r8,%r10),       %ymm9
        vmovupd 64(%r8,%r10),       %ymm10
        vmovupd 96(%r8,%r10),       %ymm11

        /* A row contribution                                   */
        vmulpd  (%rsi,%r10),        %ymm8,  %ymm12
        vmulpd  32(%rsi,%r10),      %ymm9,  %ymm13
        vaddpd  %ymm12,             %ymm0,  %ymm0
        vaddpd  %ymm13,             %ymm1,  %ymm1

        /* B row contribution                                   */
        vmulpd  (%rdx,%r10),        %ymm8,  %ymm12
        vmulpd  32(%rdx,%r10),      %ymm9,  %ymm13
        vaddpd  %ymm12,             %ymm4,  %ymm4
        vaddpd  %ymm13,             %ymm5,  %ymm5

        vmulpd  64(%rsi,%r10),      %ymm10, %ymm12
        vmulpd  96(%rsi,%r10),      %ymm11, %ymm13
        vaddpd  %ymm12,             %ymm2,  %ymm2
        vaddpd  %ymm13,             %ymm3,  %ymm3

        vmulpd  64(%rdx,%r10),      %ymm10, %ymm12
        vmulpd  96(%rdx,%r10),      %ymm11, %ymm13
        vaddpd  %ymm12,             %ymm6,  %ymm6
        vaddpd  %ymm13,             %ymm7,  %ymm7

        addq    $128, %r10
        subq    $16,  %r11
        cmpq    $16,  %r11
        jae     .Lvec

.Lfold:
        /* lane-wise reduction of the accumulators               */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0          /* A lane totals   */
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4          /* B lane totals   */

        /* horizontal sum of A lanes -> xmm12                   */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm12

        /* horizontal sum of B lanes -> xmm13                   */
        vextractf128 $1, %ymm4, %xmm5
        vaddpd  %xmm5, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm13

        /* scalar remainder (0 .. 15 elements)                  */
        testq   %r11, %r11
        jz      .Lstore
        .p2align 4
.Ltail:
        vmovsd  (%r8,%r10),  %xmm0            /* x[j]           */
        vmovsd  (%rsi,%r10), %xmm1            /* A[i][j]        */
        vmovsd  (%rdx,%r10), %xmm2            /* B[i][j]        */
        vmulsd  %xmm1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm12, %xmm12
        vmulsd  %xmm2, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm13, %xmm13
        addq    $8, %r10
        decq    %r11
        jnz     .Ltail

.Lstore:
        vmovsd  %xmm12,        (%rcx)        /* tmp[i]          */
        vmulsd  %xmm12, %xmm14, %xmm0        /* alpha * tmp[i]  */
        vmulsd  %xmm13, %xmm15, %xmm1        /* beta  * ysum    */
        vaddsd  %xmm1,  %xmm0,  %xmm0
        vmovsd  %xmm0,         (%r9)         /* y[i]            */

        addq    $8, %rcx
        addq    $8, %r9
        leaq    (%rsi,%rdi,8), %rsi          /* next row of A   */
        leaq    (%rdx,%rdi,8), %rdx          /* next row of B   */
        decq    %rax
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
