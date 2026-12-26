/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * SysV AMD64: m = rdi, n = rsi, alpha = xmm0, A = rdx, B = rcx
 *
 * B (m x n, row-major) is overwritten with  alpha * (L * B), where L is the
 * unit lower triangular matrix taken from A (m x m, row-major): the diagonal
 * is implicitly 1 and only A[k][i] with k > i is used.  A[i][i] and the
 * entries above the diagonal are never read.
 *
 * Loop order matches the reference exactly:
 *     i = 0..m-1,  k = i+1..m-1,  j = 0..n-1  (accumulation),
 *     then B[i][j] *= alpha.
 * Row i is only read from rows k > i, all of which are still untouched
 * (they are written later, at i = k), so the in-place update is safe and the
 * alpha scaling may be done on the whole row right after the k loop.
 *
 * Registers:
 *   rbx = strideB = 8*n       rbp = strideA = 8*m
 *   r12 = m, r13 = n, r14 = A, r15 = B
 *   rdi = i countdown, rsi = k countdown
 *   r8  = &B[i][0]   r9 = &A[i+1][i] (per i)   rcx = running &A[k][i]
 *   r10 = &B[k][0]   rax/rdx = running j pointers   r11 = chunk count
 *   ymm15 = alpha x4,  xmm13 = alpha x2 (= x1 for the scalar tail)
 *   ymm4  = A[k][i] x4, xmm3 = A[k][i] x2 (= x1 for the scalar tail)
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* save arguments (note: A is in rdx, B is in rcx) */
        movq    %rdi, %r12              /* m */
        movq    %rsi, %r13              /* n */
        movq    %rdx, %r14              /* A */
        movq    %rcx, %r15              /* B */

        testq   %r12, %r12
        jle     .Ldone
        testq   %r13, %r13
        jle     .Ldone

        leaq    (,%r13,8), %rbx         /* strideB = 8*n */
        leaq    (,%r12,8), %rbp         /* strideA = 8*m */

        vbroadcastsd %xmm0, %ymm15      /* alpha in all 4 lanes */
        vmovddup %xmm15, %xmm13         /* alpha in 2 lanes (low lane = alpha) */

        movq    %r15, %r8               /* &B[i][0] for i = 0 */
        leaq    (%r14,%rbp), %r9        /* &A[i+1][i] for i = 0 */
        movq    %r12, %rdi              /* i loop counter: m .. 1 */

/*-------------------------------------------------------------------- i loop */
.Li:
        leaq    -1(%rdi), %rsi          /* number of k iterations: m-1-i */
        testq   %rsi, %rsi
        jle     .Lalpha                 /* i = m-1: no k work at all */

        movq    %r9, %rcx               /* running &A[k][i] */
        leaq    (%r8,%rbx), %r10        /* running &B[k][0], k starts at i+1 */

/*-------------------------------------------------------------------- k loop */
.Lk:
        vbroadcastsd (%rcx), %ymm4      /* 4 x A[k][i] */
        vmovddup %xmm4, %xmm3           /* 2 x A[k][i] */

        movq    %r8, %rax               /* running &B[i][j] */
        movq    %r10, %rdx              /* running &B[k][j] */
        movq    %r13, %r11
        shrq    $2, %r11                /* number of 4-double chunks */
        testq   %r11, %r11
        je      .Lktail                 /* n < 4: only tails */

        testb   $1, %r11b               /* odd chunk count: peel one */
        je      .Lk2
        vmovupd (%rax), %ymm0
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        addq    $32, %rdx
        decq    %r11
        jz      .Lktail                 /* n == 4 exactly */

.Lk2:                                   /* two chunks (8 doubles) per pass */
        vmovupd (%rax), %ymm0
        vmovupd 32(%rax), %ymm2
        vmovupd (%rdx), %ymm1
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm4, %ymm1, %ymm1
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd %ymm0, (%rax)
        vmovupd %ymm2, 32(%rax)
        addq    $64, %rax
        addq    $64, %rdx
        subq    $2, %r11
        jnz     .Lk2

.Lktail:                                /* rax/rdx already at the leftovers */
        testb   $2, %r13b               /* n & 2: one 2-double step */
        je      .Lks1
        vmovupd (%rax), %xmm0
        vmovupd (%rdx), %xmm1
        vmulpd  %xmm3, %xmm1, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovupd %xmm0, (%rax)
        addq    $16, %rax
        addq    $16, %rdx
.Lks1:
        testb   $1, %r13b               /* n & 1: one scalar step */
        je      .Lknext
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  (%rax), %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)

.Lknext:
        addq    %rbp, %rcx              /* next A[k][i]: A row += m doubles */
        addq    %rbx, %r10              /* next B row */
        decq    %rsi
        jnz     .Lk

/*------------------------------------------------------------- scale by alpha */
.Lalpha:
        movq    %r8, %rax
        movq    %r13, %r11
        shrq    $2, %r11
        testq   %r11, %r11
        je      .Latail
.Lavec:
        vmulpd  (%rax), %ymm15, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        decq    %r11
        jnz     .Lavec
.Latail:
        testb   $2, %r13b
        je      .Las1
        vmulpd  (%rax), %xmm13, %xmm0
        vmovupd %xmm0, (%rax)
        addq    $16, %rax
.Las1:
        testb   $1, %r13b
        je      .Linext
        vmulsd  (%rax), %xmm13, %xmm0
        vmovsd  %xmm0, (%rax)

/*-------------------------------------------------------------------- i tail */
.Linext:
        addq    %rbx, %r8               /* next B row */
        addq    %rbp, %r9               /* &A[i+1][i] -> &A[i+2][i+1] */
        addq    $8, %r9
        decq    %rdi
        jnz     .Li

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
