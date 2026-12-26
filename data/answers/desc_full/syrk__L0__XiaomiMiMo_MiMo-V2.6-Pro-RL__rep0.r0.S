/*
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  System V AMD64:  n = rdi, m = rsi, alpha = xmm0, beta = xmm1,
 *                   C = rdx, A = rcx
 *
 *  For every row i:
 *      C[i][0..i] *= beta;
 *      for k = 0..m-1:
 *          s = alpha * A[i][k];
 *          for j = 0..i:  C[i][j] += s * A[j][k];
 *
 *  The accumulation order over k of every element is kept exactly as in the
 *  reference code, the inner j-loop is done 4 wide with AVX/AVX2 (the A column
 *  access is assembled from 4 scalar loads).
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vbroadcastsd %xmm0, %ymm14          /* ymm14 = alpha */
        vbroadcastsd %xmm1, %ymm15          /* ymm15 = beta  */

        leaq    (,%rsi,8), %r13             /* r13 = m*8   (A row stride)   */
        leaq    (,%rdi,8), %r10             /* r10 = n*8   (C row stride)   */
        movq    %rdx, %r12                  /* r12 = &C[i][0]  (increments) */
        movq    %rcx, %r15                  /* r15 = A (base, constant)     */
        movq    %rcx, %r11                  /* r11 = &A[i][0]  (increments) */
        movl    $1, %ebp                    /* ebp = len = i+1              */

.Lrow:
        cmpq    %rdi, %rbp
        ja      .Ldone

        /* ---------- C[i][0..len-1] *= beta ---------- */
        movq    %r12, %rax
        movq    %rbp, %r14
.Lscale:
        cmpq    $4, %r14
        jb      .Lscale1
        vmovupd (%rax), %ymm1
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        subq    $4, %r14
        jmp     .Lscale
.Lscale1:
        testq   %r14, %r14
        jz      .Lscaled
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm15, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        decq    %r14
        jmp     .Lscale1
.Lscaled:

        /* ---------- C[i][j] += alpha*A[i][k]*A[j][k] ---------- */
        movq    %r12, %r8                   /* r8  = &C[i][jb]               */
        movq    %r15, %r9                   /* r9  = &A[jb][0]               */
        movq    %rbp, %r14                  /* r14 = elements left in row    */

.Lblock:
        cmpq    $4, %r14
        jb      .Ltail

        leaq    (%r9,%r13), %rax            /* &A[jb+1][0] */
        leaq    (%rax,%r13), %rbx           /* &A[jb+2][0] */
        leaq    (%rbx,%r13), %rdx           /* &A[jb+3][0] */

        vmovupd (%r8), %ymm8                /* c = C[i][jb..jb+3] */
        xorq    %rcx, %rcx                  /* k = 0 */
.Lk:
        cmpq    %rsi, %rcx
        jae     .Lkend
        vmovsd  (%r11,%rcx,8), %xmm0        /* A[i][k]          */
        vmulsd  %xmm14, %xmm0, %xmm0        /* s = alpha*A[i][k] */
        vbroadcastsd %xmm0, %ymm7
        vmovsd  (%r9,%rcx,8),  %xmm1        /* A[jb ][k] */
        vmovsd  (%rax,%rcx,8), %xmm2        /* A[jb+1][k] */
        vmovsd  (%rbx,%rcx,8), %xmm3        /* A[jb+2][k] */
        vmovsd  (%rdx,%rcx,8), %xmm4        /* A[jb+3][k] */
        vunpcklpd %xmm2, %xmm1, %xmm1       /* [a0 a1] */
        vunpcklpd %xmm4, %xmm3, %xmm3       /* [a2 a3] */
        vinsertf128 $1, %xmm3, %ymm1, %ymm1 /* [a0 a1 a2 a3] */
        vfmadd231pd %ymm1, %ymm7, %ymm8
        incq    %rcx
        jmp     .Lk
.Lkend:
        vmovupd %ymm8, (%r8)
        addq    $32, %r8
        leaq    (%r9,%r13,4), %r9           /* next row of A */
        subq    $4, %r14
        jmp     .Lblock

        /* ---------- scalar tail (1..3 remaining columns) ---------- */
.Ltail:
        testq   %r14, %r14
        jz      .Lnext
.Ltailj:
        vmovsd  (%r8), %xmm8                /* c = C[i][j] (already * beta) */
        xorq    %rcx, %rcx
.Ltailk:
        cmpq    %rsi, %rcx
        jae     .Ltailkd
        vmulsd  (%r11,%rcx,8), %xmm14, %xmm0        /* s = alpha*A[i][k] */
        vfmadd231sd (%r9,%rcx,8), %xmm0, %xmm8      /* c += s * A[j][k]  */
        incq    %rcx
        jmp     .Ltailk
.Ltailkd:
        vmovsd  %xmm8, (%r8)
        addq    $8, %r8
        addq    %r13, %r9                   /* A[j+1] */
        decq    %r14
        jnz     .Ltailj

.Lnext:
        addq    %r10, %r12                  /* next row of C  */
        addq    %r13, %r11                  /* next row of A  */
        incq    %rbp                        /* len++          */
        jmp     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section        .note.GNU-stack,"",@progbits
