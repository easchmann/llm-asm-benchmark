/* call-id: 262490 */
/* void gesummv(long n, double alpha, double beta,
                const double *A, const double *B, double *tmp,
                const double *x, double *y)

   n     -> %rdi
   alpha -> %xmm0
   beta  -> %xmm1
   A     -> %rsi
   B     -> %rdx
   tmp   -> %rcx   (not needed; register reused as a counter)
   x     -> %r8
   y     -> %r9

   y[i] = alpha * (A[i,:] . x) + beta * (B[i,:] . x)
*/

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        testq   %rdi, %rdi
        jle     .Lret

        /* keep alpha / beta out of the way (xmm0/xmm1 are used inside) */
        vmovapd %xmm0, %xmm6            /* alpha */
        vmovapd %xmm1, %xmm7            /* beta  */

        movq    %rdi, %r11
        shlq    $3, %r11                /* row stride in bytes = n*8 */
        xorq    %r10, %r10              /* i = 0 */

.Lrow:
        vxorpd  %xmm2, %xmm2, %xmm2     /* A-dot accumulators */
        vxorpd  %xmm3, %xmm3, %xmm3
        vxorpd  %xmm4, %xmm4, %xmm4     /* B-dot accumulators */
        vxorpd  %xmm5, %xmm5, %xmm5
        vxorpd  %xmm12, %xmm12, %xmm12  /* scalar tail acc (A) */
        vxorpd  %xmm13, %xmm13, %xmm13  /* scalar tail acc (B) */

        xorq    %rax, %rax              /* byte offset inside the row */
        movq    %rdi, %rcx              /* remaining elements */
        subq    $8, %rcx
        js      .Ltail4

        .p2align 4
.L8:
        vmovupd (%r8,%rax), %ymm10
        vmovupd 32(%r8,%rax), %ymm11

        vmovupd (%rsi,%rax), %ymm0
        vmovupd 32(%rsi,%rax), %ymm1
        vmulpd  %ymm10, %ymm0, %ymm0
        vmulpd  %ymm11, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm3, %ymm3

        vmovupd (%rdx,%rax), %ymm0
        vmovupd 32(%rdx,%rax), %ymm1
        vmulpd  %ymm10, %ymm0, %ymm0
        vmulpd  %ymm11, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm5, %ymm5

        addq    $64, %rax
        subq    $8, %rcx
        jns     .L8

.Ltail4:
        addq    $8, %rcx                /* 0..7 elements left */
        cmpq    $4, %rcx
        jb      .Ltail1

        vmovupd (%r8,%rax), %ymm10
        vmovupd (%rsi,%rax), %ymm0
        vmulpd  %ymm10, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd (%rdx,%rax), %ymm0
        vmulpd  %ymm10, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4

        addq    $32, %rax
        subq    $4, %rcx

.Ltail1:
        testq   %rcx, %rcx
        jz      .Lreduce

        .p2align 4
.Ls1:
        vmovsd  (%r8,%rax), %xmm10
        vmovsd  (%rsi,%rax), %xmm0
        vmulsd  %xmm10, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm12, %xmm12
        vmovsd  (%rdx,%rax), %xmm0
        vmulsd  %xmm10, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm13, %xmm13
        addq    $8, %rax
        decq    %rcx
        jnz     .Ls1

.Lreduce:
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4

        vextractf128 $1, %ymm2, %xmm0
        vaddpd  %xmm0, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm0
        vaddsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm12, %xmm2, %xmm2    /* sumA */

        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm1, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm1
        vaddsd  %xmm1, %xmm4, %xmm4
        vaddsd  %xmm13, %xmm4, %xmm4    /* sumB */

        vmulsd  %xmm6, %xmm2, %xmm2     /* alpha*sumA */
        vmulsd  %xmm7, %xmm4, %xmm4     /* beta *sumB */
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9,%r10,8)

        addq    %r11, %rsi
        addq    %r11, %rdx
        incq    %r10
        cmpq    %rdi, %r10
        jl      .Lrow

        vzeroupper
.Lret:
        ret
        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
