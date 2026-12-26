/* gesummv:  y[i] = alpha * (sum_j A[i][j]*x[j]) + beta * (sum_j B[i][j]*x[j])
 *
 * System V AMD64 parameters:
 *   rdi  = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi  = A   (n x n, row major)
 *   rdx  = B   (n x n, row major)
 *   rcx  = tmp (n)
 *   r8   = x   (n)
 *   r9   = y   (n)   [pointer, used as running pointer below]
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        vmovapd %xmm0, %xmm12           /* alpha */
        vmovapd %xmm1, %xmm13           /* beta  */
        movq    %rdi, %rax              /* rows remaining */

        .p2align 4
.Lrow:
        /* clear the per-row accumulators */
        vxorpd  %ymm0, %ymm0, %ymm0     /* A partial sums 0..3  */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4     /* B partial sums 0..3  */
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %xmm14, %xmm14, %xmm14  /* scalar tail sums      */
        vxorpd  %xmm15, %xmm15, %xmm15

        movq    %r8,  %r11              /* x pointer for this row */
        movq    %rdi, %r10              /* columns left           */

        cmpq    $16, %r10
        jl      .Ltry8

        .p2align 4
.Lvec16:                                /* 16 columns per pass */
        vmovupd  0(%r11), %ymm8
        vmovupd  0(%rsi), %ymm10
        vmulpd   %ymm8, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm0, %ymm0
        vmovupd  0(%rdx), %ymm11
        vmulpd   %ymm8, %ymm11, %ymm11
        vaddpd   %ymm11, %ymm4, %ymm4

        vmovupd  32(%r11), %ymm9
        vmovupd  32(%rsi), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm1, %ymm1
        vmovupd  32(%rdx), %ymm11
        vmulpd   %ymm9, %ymm11, %ymm11
        vaddpd   %ymm11, %ymm5, %ymm5

        vmovupd  64(%r11), %ymm8
        vmovupd  64(%rsi), %ymm10
        vmulpd   %ymm8, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm2, %ymm2
        vmovupd  64(%rdx), %ymm11
        vmulpd   %ymm8, %ymm11, %ymm11
        vaddpd   %ymm11, %ymm6, %ymm6

        vmovupd  96(%r11), %ymm9
        vmovupd  96(%rsi), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm3, %ymm3
        vmovupd  96(%rdx), %ymm11
        vmulpd   %ymm9, %ymm11, %ymm11
        vaddpd   %ymm11, %ymm7, %ymm7

        addq    $128, %r11
        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16, %r10
        cmpq    $16, %r10
        jge     .Lvec16

.Ltry8:                                 /* 8 columns per pass */
        cmpq    $8, %r10
        jl      .Ltail

        vmovupd  0(%r11), %ymm8
        vmovupd  0(%rsi), %ymm10
        vmulpd   %ymm8, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm0, %ymm0
        vmovupd  0(%rdx), %ymm11
        vmulpd   %ymm8, %ymm11, %ymm11
        vaddpd   %ymm11, %ymm4, %ymm4

        vmovupd  32(%r11), %ymm9
        vmovupd  32(%rsi), %ymm10
        vmulpd   %ymm9, %ymm10, %ymm10
        vaddpd   %ymm10, %ymm1, %ymm1
        vmovupd  32(%rdx), %ymm11
        vmulpd   %ymm9, %ymm11, %ymm11
        vaddpd   %ymm11, %ymm5, %ymm5

        addq    $64, %r11
        addq    $64, %rsi
        addq    $64, %rdx
        subq    $8, %r10

.Ltail:                                 /* remaining 0..7 columns, scalar */
        testq   %r10, %r10
        jz      .Lreduce
.Ltail_loop:
        vmovsd  0(%r11), %xmm8
        vmovsd  0(%rsi), %xmm10
        vmulsd  %xmm8, %xmm10, %xmm10
        vaddsd  %xmm10, %xmm14, %xmm14
        vmovsd  0(%rdx), %xmm11
        vmulsd  %xmm8, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm15, %xmm15
        addq    $8, %r11
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r10
        jnz     .Ltail_loop

.Lreduce:
        /* horizontal sum of the A accumulators -> xmm0 */
        vaddpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm3, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm10
        vaddpd   %xmm10, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm10
        vaddsd   %xmm10, %xmm0, %xmm0
        vaddsd   %xmm14, %xmm0, %xmm0       /* sumA */

        /* horizontal sum of the B accumulators -> xmm4 */
        vaddpd   %ymm5, %ymm4, %ymm4
        vaddpd   %ymm7, %ymm6, %ymm6
        vaddpd   %ymm6, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm11
        vaddpd   %xmm11, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm11
        vaddsd   %xmm11, %xmm4, %xmm4
        vaddsd   %xmm15, %xmm4, %xmm4       /* sumB */

        vmovsd   %xmm0, 0(%rcx)             /* tmp[i] = sumA */
        vmulsd   %xmm12, %xmm0, %xmm0       /* alpha * sumA  */
        vmulsd   %xmm13, %xmm4, %xmm4       /* beta  * sumB  */
        vaddsd   %xmm4, %xmm0, %xmm0        /* y[i]          */
        vmovsd   %xmm0, 0(%r9)

        addq    $8, %r9
        addq    $8, %rcx
        decq    %rax
        jnz     .Lrow

        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
