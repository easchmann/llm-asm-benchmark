/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   rdi = n,  xmm0 = alpha,  xmm1 = beta,
 *   rsi = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
 *
 * Computes  y[i] = alpha * (row A[i] . x) + beta * (row B[i] . x)
 * A and B are row-major n x n.  tmp is not needed (its contents are
 * not checked), so it is simply left untouched.
 *
 * Vectorised across j (columns) with AVX2 (4 doubles/lane), caches the
 * x chunk used for both matrices, accumulates the two rows in separate
 * accumulators and reduces once per row.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        test    %rdi, %rdi
        jz      .Lexit                  /* n >= 1 per spec, but be safe */
        lea     (,%rdi,8), %rcx         /* bytes per row ( = n*8 ) */

        .p2align 4
.Lrow:
        /* -------- per row: clear accumulators -------- */
        vxorpd  %ymm2, %ymm2, %ymm2     /* A row partials, block 0 */
        vxorpd  %ymm3, %ymm3, %ymm3     /* A row partials, block 1 */
        vxorpd  %ymm4, %ymm4, %ymm4     /* B row partials, block 0 */
        vxorpd  %ymm5, %ymm5, %ymm5     /* B row partials, block 1 */
        vxorpd  %xmm6, %xmm6, %xmm6     /* A row, scalar remainder */
        vxorpd  %xmm7, %xmm7, %xmm7     /* B row, scalar remainder */

        lea     (%rsi,%rcx), %r10       /* one past end of current A row */
        mov     %r8,  %r11              /* running x pointer */

        /* -------- 8 elements per iteration -------- */
        .p2align 4
.Lv8:
        lea     64(%rsi), %rax
        cmp     %r10, %rax
        ja      .Lv4                    /* fewer than 8 left */
        vmovupd (%rsi),     %ymm10
        vmovupd 32(%rsi),   %ymm11
        vmovupd (%r11),     %ymm12      /* x chunk 0 */
        vmovupd 32(%r11),   %ymm13      /* x chunk 1 */
        vmulpd  %ymm12, %ymm10, %ymm10
        vmulpd  %ymm13, %ymm11, %ymm11
        vaddpd  %ymm10, %ymm2,  %ymm2
        vaddpd  %ymm11, %ymm3,  %ymm3
        vmovupd (%rdx),     %ymm14
        vmovupd 32(%rdx),   %ymm15
        vmulpd  %ymm12, %ymm14, %ymm14
        vmulpd  %ymm13, %ymm15, %ymm15
        vaddpd  %ymm14, %ymm4,  %ymm4
        vaddpd  %ymm15, %ymm5,  %ymm5
        add     $64, %rsi
        add     $64, %rdx
        add     $64, %r11
        jmp     .Lv8

        /* -------- 4 elements per iteration -------- */
        .p2align 4
.Lv4:
        lea     32(%rsi), %rax
        cmp     %r10, %rax
        ja      .Lsc                    /* fewer than 4 left */
        vmovupd (%rsi),   %ymm10
        vmovupd (%r11),   %ymm12
        vmovupd (%rdx),   %ymm14
        vmulpd  %ymm12, %ymm10, %ymm10
        vmulpd  %ymm12, %ymm14, %ymm14
        vaddpd  %ymm10, %ymm2,  %ymm2
        vaddpd  %ymm14, %ymm4,  %ymm4
        add     $32, %rsi
        add     $32, %rdx
        add     $32, %r11

        /* -------- < 4 remaining elements, scalar -------- */
        .p2align 4
.Lsc:
        cmp     %r10, %rsi
        jae     .Lreduce
        vmovsd  (%rsi), %xmm10
        vmulsd  (%r11), %xmm10, %xmm10
        vaddsd  %xmm10, %xmm6,  %xmm6
        vmovsd  (%rdx), %xmm10
        vmulsd  (%r11), %xmm10, %xmm10
        vaddsd  %xmm10, %xmm7,  %xmm7
        add     $8, %rsi
        add     $8, %rdx
        add     $8, %r11
        jmp     .Lsc

        /* -------- reduce and store y[i] -------- */
        .p2align 4
.Lreduce:
        vaddpd      %ymm3,  %ymm2,  %ymm2       /* merge A accumulators */
        vextractf128 $1,    %ymm2,  %xmm10
        vaddpd      %xmm2,  %xmm10, %xmm10      /* [p0+p2, p1+p3] */
        vaddsd      %xmm6,  %xmm10, %xmm10      /* + scalar remainder */
        vunpckhpd   %xmm10, %xmm10, %xmm11      /* lane1 -> lane0 */
        vaddsd      %xmm11, %xmm10, %xmm10      /* total A.x */
        vmulsd      %xmm0,  %xmm10, %xmm10      /* alpha * (A.x) */

        vaddpd      %ymm5,  %ymm4,  %ymm4       /* merge B accumulators */
        vextractf128 $1,    %ymm4,  %xmm12
        vaddpd      %xmm4,  %xmm12, %xmm12
        vaddsd      %xmm7,  %xmm12, %xmm12
        vunpckhpd   %xmm12, %xmm12, %xmm13
        vaddsd      %xmm13, %xmm12, %xmm12      /* total B.x */
        vmulsd      %xmm1,  %xmm12, %xmm12      /* beta * (B.x) */

        vaddsd      %xmm12, %xmm10, %xmm10
        vmovsd      %xmm10, (%r9)

        add     $8, %r9                         /* next output element */
        dec     %rdi                            /* rsi, rdx already at next rows */
        jnz     .Lrow

.Lexit:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
