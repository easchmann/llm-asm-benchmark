/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
 *
 *   for (i = 0; i < n; ++i)
 *       for (j = 0; j <= i; ++j)
 *           C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k]*A[j][k];
 *
 * C : n x n (row-major), A : n x m (row-major).
 * Only the lower triangle (j <= i) of C is written; the rest is untouched.
 *
 * System V AMD64 ABI:
 *   %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta,
 *   %rdx = C (input/output), %rcx = A (const).
 *
 * Register use
 *   callee-saved: rbx = n,  r12 = m,  r13 = A0,  r14 = 8*m (A row stride),
 *                 r15 = 8*n (C row stride)
 *   volatile    : rdi = i,  rax = &A[i][0],  rcx = &C[i][0],
 *                 rdx = &A[j][0],  rsi = &C[i][j],  r8 = j,
 *                 r9/r11 = streaming pointers of the dot product,
 *                 r10 = inner loop counters
 *   vectors     : ymm0/ymm1 dot accumulators, xmm4 scalar tail accumulator,
 *                 xmm15 = alpha, xmm14 = beta
 */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* --- argument homes, byte strides, scalar constants ------------- */
        movq    %rdi, %rbx                  /* rbx = n                   */
        movq    %rsi, %r12                  /* r12 = m                   */
        movq    %rcx, %r13                  /* r13 = A base              */
        movq    %rdx, %rcx                  /* rcx = running C row ptr   */

        movq    %r12, %r14
        shlq    $3, %r14                    /* r14 = 8*m  (A row stride) */
        movq    %rbx, %r15
        shlq    $3, %r15                    /* r15 = 8*n  (C row stride) */

        vmovapd %xmm0, %xmm15               /* alpha                     */
        vmovapd %xmm1, %xmm14               /* beta                      */

        movq    %r13, %rax                  /* rax = &A[i][0]            */
        xorl    %edi, %edi                  /* i = 0                     */

        /* ================= i = 0 .. n-1 ================================= */
        .p2align 4
.LI:
        cmpq    %rbx, %rdi
        jge     .Ldone                      /* i >= n -> finish          */

        movq    %r13, %rdx                  /* rdx = &A[j][0] = A0       */
        movq    %rcx, %rsi                  /* rsi = &C[i][j] = &C[i][0] */
        xorl    %r8d, %r8d                  /* j = 0                     */

        /* ================= j = 0 .. i ================================== */
        .p2align 4
.LJ:
        cmpq    %rdi, %r8
        jg      .LJdone                     /* j > i -> next row         */

        /* ---- dot(A[i][*], A[j][*]) ----------------------------------- */
        vxorps  %ymm0, %ymm0, %ymm0         /* acc0 = 0 (4 doubles)      */
        vxorps  %ymm1, %ymm1, %ymm1         /* acc1 = 0 (4 doubles)      */
        vxorps  %xmm4, %xmm4, %xmm4         /* scalar tail accumulator   */

        movq    %rax, %r9                   /* r9  = scan ptr of A[i][*] */
        movq    %rdx, %r11                  /* r11 = scan ptr of A[j][*] */

        /* main loop: 8 doubles per turn (two independent FMA chains) */
        movq    %r12, %r10
        shrq    $3, %r10                    /* m >> 3 rounds of 8        */
        testq   %r10, %r10
        jz      .Lno8
        .p2align 4
.Lk8:
        vmovupd (%r9), %ymm2
        vmovupd (%r11), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm0     /* acc0 += a*b               */
        vmovupd 32(%r9), %ymm2
        vmovupd 32(%r11), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm1     /* acc1 += a*b               */
        addq    $64, %r9
        addq    $64, %r11
        decq    %r10
        jnz     .Lk8
.Lno8:

        /* optional 4-double chunk */
        testq   $4, %r12
        jz      .Lno4
        vmovupd (%r9), %ymm2
        vmovupd (%r11), %ymm3
        vfmadd231pd %ymm3, %ymm2, %ymm1
        addq    $32, %r9
        addq    $32, %r11
.Lno4:

        /* scalar tail: m & 3 elements, exactly the remaining ones */
        movq    %r12, %r10
        andl    $3, %r10d
        jz      .Lntail
        .p2align 4
.Lk1:
        vmovsd  (%r9), %xmm2
        vfmadd231sd (%r11), %xmm2, %xmm4    /* acc4 += a*b               */
        addq    $8, %r9
        addq    $8, %r11
        decq    %r10
        jnz     .Lk1
.Lntail:

        /* ---- horizontal reduction ------------------------------------ */
        vaddpd      %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd      %xmm1, %xmm0, %xmm0
        vpermilpd   $1, %xmm0, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0     /* xmm0 = sum of the vectors */
        vaddsd      %xmm4, %xmm0, %xmm0     /* + scalar tail             */

        /* ---- C[i][j] = beta*C[i][j] + alpha*sum ---------------------- */
        vmulsd  %xmm15, %xmm0, %xmm5        /* alpha * sum               */
        vmovsd  (%rsi), %xmm6               /* C[i][j]                   */
        vfmadd231sd %xmm14, %xmm6, %xmm5    /* beta*C + alpha*sum        */
        vmovsd  %xmm5, (%rsi)

        /* ---- next j ------------------------------------------------- */
        addq    %r14, %rdx                  /* next row of A (j)         */
        addq    $8,   %rsi                  /* next column of C, j<=i    */
        incq    %r8
        jmp     .LJ

        /* ---- next i ------------------------------------------------- */
.LJdone:
        addq    %r14, %rax                  /* next A row (i)            */
        addq    %r15, %rcx                  /* next C row (i)            */
        incq    %rdi
        jmp     .LI

        /* ---- epilogue ----------------------------------------------- */
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
