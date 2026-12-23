/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A : m x m, row-major, unit lower triangular (only A[k][i], k > i, is used)
 * B : m x n, row-major, overwritten with the result
 *
 *   for (i = 0; i < m; i++)
 *     for (j = 0; j < n; j++) {
 *       for (k = i + 1; k < m; k++)
 *         B[i*n+j] += A[k*m+i] * B[k*n+j];
 *       B[i*n+j] *= alpha;
 *     }
 *
 * The i loop runs upwards: rows k > i of B must still hold their input values
 * when row i is computed (row i is written only during iteration i).
 *
 * The reduction over k is performed in the exact order of the C source with
 * *unfused* packed multiply and packed add (no FMA), and is kept in a register
 * accumulator, so the arithmetic (one rounding per mul and per add) is
 * bit-identical to the C code.
 *
 * Vectorisation is over j (the contiguous dimension of B): 4 columns of B are
 * processed per 256-bit AVX step.  The trailing (n & 3) columns are processed
 * with scalar SSE code; that loop runs at most three times per row, never
 * touches memory outside B, and uses the same rounding order.
 *
 * System V AMD64: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B.
 */

        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* r8  = 8*m : byte stride between two consecutive rows of A        */
        movq    %rdi, %r8
        shlq    $3, %r8
        /* r9  = 8*n : byte stride between two consecutive rows of B        */
        movq    %rsi, %r9
        shlq    $3, %r9
        /* r10 = 8*(n & ~3) : byte length of the 4-wide part of one row of B */
        movq    %rsi, %r10
        andq    $-4, %r10
        shlq    $3, %r10

        /* ymm15 = [alpha alpha alpha alpha]  (xmm15 = [alpha alpha])       */
        vmovddup    %xmm0, %xmm15
        vinsertf128 $1, %xmm15, %ymm15, %ymm15

        xorq    %r15, %r15            /* i = 0                               */
        movq    %rcx, %r12            /* r12 = &B[i*n]                       */
        leaq    (%rdx,%r8), %r14      /* r14 = &A[(i+1)*m + i]               */

/* ------------------------------ outer loop over i ----------------------- */
        .p2align 4
.Li:
        cmpq    %rdi, %r15            /* i < m ?                             */
        jae     .Lret

        /* r13 = number of k terms for this row = m - i - 1                  */
        movq    %rdi, %r13
        subq    %r15, %r13
        decq    %r13

/* ------------------------------ 4 columns per chunk --------------------- */
        xorq    %rax, %rax            /* rax = byte offset j                 */
        .p2align 4
.Lj4:
        cmpq    %r10, %rax
        jae     .Lj1

        vmovupd (%r12,%rax), %ymm0    /* acc = B[i][j .. j+3]                */
        leaq    (%r12,%r9), %rsi      /* rsi = &B[(i+1)*n + j]               */
        addq    %rax, %rsi
        movq    %r14, %rdx            /* rdx = &A[(i+1)*m + i]               */
        movq    %r13, %rcx            /* rcx = k terms left                  */
        testq   %rcx, %rcx
        jz      .Lk4end
.Lk4:
        vbroadcastsd (%rdx), %ymm1    /* ymm1 = A[k][i]                      */
        vmulpd  (%rsi), %ymm1, %ymm2  /* ymm2 = A[k][i] * B[k][j .. j+3]     */
        vaddpd  %ymm2, %ymm0, %ymm0   /* acc += ...   (unfused mulpd + add)  */
        addq    %r8, %rdx             /* next k : A row stride               */
        addq    %r9, %rsi             /* next k : B row stride               */
        decq    %rcx
        jnz     .Lk4
.Lk4end:
        vmulpd  %ymm15, %ymm0, %ymm0  /* acc *= alpha                        */
        vmovupd %ymm0, (%r12,%rax)
        addq    $32, %rax
        jmp     .Lj4

/* ------------------------------ remaining n & 3 columns ----------------- */
.Lj1:
        movq    %r10, %rax
        .p2align 4
.Lj1loop:
        cmpq    %r9, %rax             /* all n columns done ?                */
        jae     .Lnext

        vmovsd  (%r12,%rax), %xmm0    /* acc = B[i][j]                       */
        leaq    (%r12,%r9), %rsi      /* rsi = &B[(i+1)*n + j]               */
        addq    %rax, %rsi
        movq    %r14, %rdx            /* rdx = &A[(i+1)*m + i]               */
        movq    %r13, %rcx
        testq   %rcx, %rcx
        jz      .Lk1end
.Lk1:
        vmovsd  (%rdx), %xmm1         /* A[k][i]                             */
        vmulsd  (%rsi), %xmm1, %xmm1  /* A[k][i] * B[k][j]                   */
        vaddsd  %xmm1, %xmm0, %xmm0   /* unfused mul then add                */
        addq    %r8, %rdx
        addq    %r9, %rsi
        decq    %rcx
        jnz     .Lk1
.Lk1end:
        vmulsd  %xmm15, %xmm0, %xmm0  /* acc *= alpha                        */
        vmovsd  %xmm0, (%r12,%rax)
        addq    $8, %rax
        jmp     .Lj1loop

/* ------------------------------ next row -------------------------------- */
.Lnext:
        addq    %r9, %r12             /* &B[(i+1)*n]                         */
        addq    %r8, %r14             /* advance the A column pointer        */
        addq    $8, %r14              /* ... by 8*(m+1) -> &A[(i+2)*m + i+1] */
        incq    %r15
        jmp     .Li

/* ------------------------------ epilogue -------------------------------- */
.Lret:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
