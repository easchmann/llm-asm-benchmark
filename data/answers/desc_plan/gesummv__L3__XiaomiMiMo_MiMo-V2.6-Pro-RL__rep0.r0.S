/*
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * Row-major n x n matrices A, B; tmp is scratch (unused here); x,y length n.
 *
 *   dotA(i) = sum_j A[i][j]*x[j]
 *   dotB(i) = sum_j B[i][j]*x[j]
 *   y[i]    = alpha*dotA(i) + beta*dotB(i)
 *
 * System V AMD64:  rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B,
 *                  rcx=tmp (unused), r8=x, r9=y
 *
 * Only caller-saved registers are used, nothing is pushed, no calls.
 */

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        /* rax = 8*n = row stride in bytes (rdi keeps n forever) */
        movq    %rdi, %rax
        salq    $3, %rax

        /* r11 = mv = n & ~3 : number of columns handled by the vector loop */
        movq    %rdi, %r11
        andq    $-4, %r11

        /* r10 = i = 0 (row counter) */
        xorl    %r10d, %r10d

        cmpq    %rdi, %r10
        jge     .Ldone

        .p2align 4
.Lrow:
        /* per-row accumulators: ymm2 = dotA (vector part), ymm3 = dotB */
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        /* scalar tail accumulators (kept separate: VEX scalar ops clobber lanes) */
        xorps   %xmm8, %xmm8
        xorps   %xmm9, %xmm9

        xorq    %rcx, %rcx              /* j = 0 (element index) */
        testq   %r11, %r11
        je      .Ltail                  /* n < 4 -> nothing to vectorize */

        .p2align 4
.Lvec:
        vmovupd (%rsi,%rcx,8), %ymm4    /* A[i][j..j+3] */
        vmovupd (%rdx,%rcx,8), %ymm5    /* B[i][j..j+3] */
        vmovupd (%r8,%rcx,8),  %ymm6    /* x[j..j+3]    */
        vmulpd  %ymm6, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm6, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $4, %rcx
        cmpq    %r11, %rcx
        jb      .Lvec

        .p2align 4
.Ltail:
        cmpq    %rdi, %rcx
        jge     .Lreduce
        .p2align 4
.Ltailloop:
        vmovsd  (%rsi,%rcx,8), %xmm10
        vmulsd  (%r8,%rcx,8), %xmm10, %xmm10
        vaddsd  %xmm10, %xmm8, %xmm8
        vmovsd  (%rdx,%rcx,8), %xmm11
        vmulsd  (%r8,%rcx,8), %xmm11, %xmm11
        vaddsd  %xmm11, %xmm9, %xmm9
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Ltailloop

.Lreduce:
        /* dotA = hsum(ymm2) + xmm8 */
        vextractf128 $1, %ymm2, %xmm12
        vaddpd  %xmm2, %xmm12, %xmm12
        vshufpd $1, %xmm12, %xmm12, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm10
        vaddsd  %xmm8, %xmm10, %xmm10

        /* dotB = hsum(ymm3) + xmm9 */
        vextractf128 $1, %ymm3, %xmm12
        vaddpd  %xmm3, %xmm12, %xmm12
        vshufpd $1, %xmm12, %xmm12, %xmm13
        vaddsd  %xmm13, %xmm12, %xmm11
        vaddsd  %xmm9, %xmm11, %xmm11

        /* y[i] = alpha*dotA + beta*dotB */
        vmulsd  %xmm0, %xmm10, %xmm10
        vmulsd  %xmm1, %xmm11, %xmm11
        vaddsd  %xmm11, %xmm10, %xmm10
        vmovsd  %xmm10, (%r9)

        addq    %rax, %rsi              /* next A row */
        addq    %rax, %rdx              /* next B row */
        addq    $8, %r9                 /* next y element */
        incq    %r10
        cmpq    %rdi, %r10
        jb      .Lrow

.Ldone:
        vzeroupper
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
