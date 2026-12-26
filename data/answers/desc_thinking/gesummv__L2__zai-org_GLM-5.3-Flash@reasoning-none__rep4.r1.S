/*
 * gesummv.S -- y = alpha*A*x + beta*B*x for row-major n-by-n A and B.
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * System V AMD64 registers:
 *   rdi = n       rsi = A      rdx = B      rcx = tmp
 *   r8  = x       r9  = y      xmm0 = alpha, xmm1 = beta
 *
 * For each row i two dot products are formed,
 *      dA = sum_j A[i][j]*x[j]      dB = sum_j B[i][j]*x[j]
 * using 128-bit AVX with two columns per iteration and a single accumulator
 * per matrix (low lane sums the even columns, high lane the odd columns).
 * The two partials of each accumulator are folded with plain scalar
 * loads/adds through a small stack scratch area, so the result depends on no
 * horizontal-shuffle specifics.  Finally  y[i] = alpha*dA + beta*dB.
 *
 * Bounds are respected strictly: the pair loop only touches whole 16-byte
 * chunks (floor(n/2)*16 bytes) and the guarded scalar tail handles the odd
 * remainder; nothing is ever read past the end of a row.
 *
 * tmp is not needed here and is left untouched.  Only 128-bit AVX is used
 * (no AVX-512, no FMA).  Leaf function; no calls; only caller-saved
 * registers are modified.
 */

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        testq   %rdi, %rdi              /* defensive: n <= 0 -> nothing to do */
        jle     .Lzero

        subq    $40, %rsp               /* stack scratch for the two folds */
        movq    %rdi, %r11
        shlq    $3, %r11                /* r11 = row stride in bytes = 8n */
        movq    %r11, %r10
        andq    $-16, %r10              /* r10 = bytes covered by column pairs */

.Lrow:                                  /* -------- compute y[i] -------- */
        vxorpd  %xmm2, %xmm2, %xmm2     /* accA = [even cols, odd cols] */
        vxorpd  %xmm3, %xmm3, %xmm3     /* accB = [even cols, odd cols] */
        xorl    %eax, %eax              /* column byte offset */
        jmp     .LpairsTest

.Lpairs:                                /* two columns per iteration */
        vmovupd (%rsi,%rax), %xmm4      /* A[i][j], A[i][j+1] */
        vmovupd (%r8,%rax),  %xmm5      /* x[j], x[j+1] */
        vmulpd  %xmm5, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2     /* accA += A*x */
        vmovupd (%rdx,%rax), %xmm4      /* B[i][j], B[i][j+1] */
        vmulpd  %xmm5, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3     /* accB += B*x */
        addq    $16, %rax

.LpairsTest:
        cmpq    %r10, %rax
        jb      .Lpairs

        cmpq    %r11, %rax              /* odd remainder column(s)? */
        jae     .Lfold
.Ltail:
        vmovsd  (%rsi,%rax), %xmm4      /* A[i][j] */
        vmulsd  (%r8,%rax), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  (%rdx,%rax), %xmm4      /* B[i][j] */
        vmulsd  (%r8,%rax), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Ltail

.Lfold:                                 /* fold 2-lane partial sums */
        vmovupd %xmm2, (%rsp)           /* [dA_even, dA_odd] */
        vmovupd %xmm3, 16(%rsp)         /* [dB_even, dB_odd] */
        vmovsd  (%rsp), %xmm4
        vaddsd  8(%rsp), %xmm4, %xmm4   /* dA = dot(A[i], x) */
        vmovsd  16(%rsp), %xmm5
        vaddsd  24(%rsp), %xmm5, %xmm5  /* dB = dot(B[i], x) */
        vmulsd  %xmm0, %xmm4, %xmm4     /* alpha * dA */
        vmulsd  %xmm1, %xmm5, %xmm5     /* beta  * dB */
        vaddsd  %xmm5, %xmm4, %xmm4     /* y[i] */
        vmovsd  %xmm4, (%r9)
        addq    $8, %r9

        addq    %r11, %rsi              /* advance one row in A */
        addq    %r11, %rdx              /* advance one row in B */
        decq    %rdi
        jne     .Lrow

        addq    $40, %rsp
.Lzero:
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
