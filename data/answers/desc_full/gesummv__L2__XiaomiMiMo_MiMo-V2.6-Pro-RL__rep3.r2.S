/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B, double *tmp,
 *              const double *x, double *y);
 *
 *   y[i] = alpha * sum_j A[i*n+j] * x[j]
 *        + beta  * sum_j B[i*n+j] * x[j]
 *
 * A and B are n*n matrices stored row-major.  tmp is scratch only
 * (tmp[i] = A row i * x); its final contents are not checked.
 *
 * System V AMD64 ABI (AT&T syntax):
 *   %rdi = n, %xmm0 = alpha, %xmm1 = beta,
 *   %rsi = A, %rdx = B, %rcx = tmp, %r8 = x, %r9 = y
 *
 * Only SSE2/AVX/AVX2 instructions are used; no calls; no AVX-512.
 * Only caller-saved registers are touched (%rax, %rdi, %r10, %r11),
 * so all callee-saved registers (rbx, rbp, r12-r15) are preserved.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        vmovapd %xmm0, %xmm8                /* xmm8 = alpha */
        vmovapd %xmm1, %xmm9                /* xmm9 = beta  */

        movq    %rdi, %r10
        salq    $3, %r10                    /* r10 = 8*n = bytes per row */
        movq    %rdi, %r11                  /* r11 = rows still to do    */

        /* %rsi = current A row, %rdx = current B row,
         * %rcx = current tmp element, %r9 = current y element,
         * %r8 = x (fixed base), %rax = byte offset inside the row,
         * %rdi = scratch only (n no longer needed)
         */

.Lrow:
        vxorpd  %ymm12, %ymm12, %ymm12      /* A accumulators, chunk 0 */
        vxorpd  %ymm13, %ymm13, %ymm13      /* A accumulators, chunk 1 */
        vxorpd  %ymm14, %ymm14, %ymm14      /* B accumulators, chunk 0 */
        vxorpd  %ymm15, %ymm15, %ymm15      /* B accumulators, chunk 1 */
        vxorpd  %ymm6, %ymm6, %ymm6         /* scalar tail (xmm6)       */
        vxorpd  %ymm7, %ymm7, %ymm7         /* scalar tail (xmm7)       */

        xorq    %rax, %rax                  /* k = 0 */

        /* vector part: consume 8 elements while at least 8 are left */
.Lvec:
        movq    %r10, %rdi
        subq    %rax, %rdi                  /* rdi = remaining bytes   */
        cmpq    $64, %rdi
        jb      .Lvec4

        vmovupd (%r8,%rax), %ymm0           /* x[k..k+3]   */
        vmovupd 32(%r8,%rax), %ymm1         /* x[k+4..k+7] */

        vmulpd  (%rsi,%rax), %ymm0, %ymm2   /* A row * x, chunk 0 */
        vaddpd  %ymm2, %ymm12, %ymm12
        vmulpd  32(%rsi,%rax), %ymm1, %ymm3 /* A row * x, chunk 1 */
        vaddpd  %ymm3, %ymm13, %ymm13

        vmulpd  (%rdx,%rax), %ymm0, %ymm4   /* B row * x, chunk 0 */
        vaddpd  %ymm4, %ymm14, %ymm14
        vmulpd  32(%rdx,%rax), %ymm1, %ymm5 /* B row * x, chunk 1 */
        vaddpd  %ymm5, %ymm15, %ymm15

        addq    $64, %rax
        jmp     .Lvec

        /* 4..7 elements left: one 32-byte chunk */
.Lvec4:
        cmpq    $32, %rdi
        jb      .Ltail

        vmovupd (%r8,%rax), %ymm0           /* x[k..k+3] */
        vmulpd  (%rsi,%rax), %ymm0, %ymm2   /* A row * x */
        vaddpd  %ymm2, %ymm12, %ymm12
        vmulpd  (%rdx,%rax), %ymm0, %ymm4   /* B row * x */
        vaddpd  %ymm4, %ymm14, %ymm14
        addq    $32, %rax

        /* at most 3 trailing elements */
.Ltail:
        cmpq    %rax, %r10
        jbe     .Lreduce
.Lsc:
        vmovsd  (%rsi,%rax), %xmm2
        vmulsd  (%r8,%rax), %xmm2, %xmm2     /* A[k] * x[k] */
        vaddsd  %xmm2, %xmm6, %xmm6

        vmovsd  (%rdx,%rax), %xmm4
        vmulsd  (%r8,%rax), %xmm4, %xmm4     /* B[k] * x[k] */
        vaddsd  %xmm4, %xmm7, %xmm7

        addq    $8, %rax
        cmpq    %rax, %r10
        ja      .Lsc

        /* horizontal reduction of the vector accumulators */
.Lreduce:
        vaddpd      %ymm13, %ymm12, %ymm12
        vextractf128 $1, %ymm12, %xmm13
        vaddpd      %xmm13, %xmm12, %xmm12
        vpermilpd   $1, %xmm12, %xmm13
        vaddsd      %xmm13, %xmm12, %xmm12
        vaddsd      %xmm6, %xmm12, %xmm12    /* sA = A row * x */

        vaddpd      %ymm15, %ymm14, %ymm14
        vextractf128 $1, %ymm14, %xmm15
        vaddpd      %xmm15, %xmm14, %xmm14
        vpermilpd   $1, %xmm14, %xmm15
        vaddsd      %xmm15, %xmm14, %xmm14
        vaddsd      %xmm7, %xmm14, %xmm14    /* sB = B row * x */

        vmovsd  %xmm12, (%rcx)               /* tmp[i] = sA (scratch) */
        vmulsd  %xmm8, %xmm12, %xmm0         /* alpha * sA */
        vmulsd  %xmm9, %xmm14, %xmm1         /* beta  * sB */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)                 /* y[i] = alpha*sA + beta*sB */

        /* next row */
        addq    %r10, %rsi                   /* A += n */
        addq    %r10, %rdx                   /* B += n */
        addq    $8, %rcx                     /* tmp++ */
        addq    $8, %r9                      /* y++   */
        decq    %r11
        jnz     .Lrow

        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
