/*
 * gemm:  C = alpha * A * B + beta * C
 *
 *   A is ni x nk, B is nk x nj, C is ni x nj, all stored row-major.
 *   (element (i,j) of a matrix with c columns lives at index i*c + j)
 *
 *   void gemm(long ni, long nj, long nk, double alpha, double beta,
 *             double *C, const double *A, const double *B);
 *
 *   System V AMD64 register mapping
 *     rdi = ni   rsi = nj    rdx = nk
 *     rcx = C    r8  = A     r9  = B
 *     xmm0 = alpha           xmm1 = beta
 *
 *   Algorithm: rows are processed in pairs of 2, columns in chunks of 4
 *   (one YMM register).  The inner k-loop keeps one accumulator per row,
 *   sums k = 0 .. nk-1 in order (never re-associated, no FMA), so the
 *   arithmetic matches a naive scalar implementation element by element.
 *   Columns that are not a multiple of 4 (0 .. 3 of them) are done with a
 *   scalar SSE2 tail.
 *
 *   Register notation
 *     rbx = nk            rbp = B base
 *     r13 = strB = strC = 8*nj      r14 = rows still to do
 *     r10 = &A[i][0]      r11 = &A[i+1][0]
 *     rdx = &C[i][j]      rsi = &C[i+1][j]   rdi = &B[0][j]
 *     r8  = end of C row i ( = &C[i][nj] = &C[i+1][0] )
 *     rax, r12, r15 = running A / A / B pointers inside the k-loop
 *     r9  = end of the A row ( = &A[i][nk] ), used as k-loop bound
 *     xmm13 = alpha, xmm15 = beta, ymm14 = [beta,beta,beta,beta]
 */

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------------------------------------------------------- */
        /* scalars                                                     */
        /* ---------------------------------------------------------- */
        vmovapd        %xmm0, %xmm13          /* alpha                */
        vmovapd        %xmm1, %xmm15          /* beta                 */
        vbroadcastsd   %xmm15, %ymm14         /* [beta b beta b ...]  */

        /* ---------------------------------------------------------- */
        /* integer arguments -> long-lived registers                   */
        /* ---------------------------------------------------------- */
        movq    %rdx, %rbx                   /* nk                   */
        movq    %r9,  %rbp                   /* B base               */
        leaq    (,%rsi,8), %r13              /* strB = strC = 8*nj   */
        movq    %rdi, %r14                   /* rows left = ni       */
        movq    %r8,  %rax                   /* &A[0][0]             */
        movq    %rcx, %rdx                   /* &C[0][0]             */

        cmpq    $2, %r14
        jb      .Lodd_test

        .p2align 4
/* ================================================================== */
/*  two rows at a time                                                 */
/* ================================================================== */
.Lpair:
        leaq    (%rax,%rbx,8), %r11          /* &A[i+1][0]           */
        movq    %rax, %r10                   /* &A[i][0]             */
        leaq    (%rdx,%r13), %r8             /* &C[i][nj]  (row end) */
        leaq    (%rdx,%r13), %rsi            /* &C[i+1][0]           */
        movq    %rbp, %rdi                   /* &B[0][0]             */

        .p2align 4
/* ---- column loop, 4 columns per iteration ------------------------ */
.Lpair_v:
        leaq    32(%rdx), %rcx
        cmpq    %r8, %rcx
        ja      .Lpair_v_done

        vmovupd (%rdx), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0         /* beta * C[i][j..j+3]  */
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm14, %ymm1, %ymm1         /* beta * C[i+1][j..j+3]*/

        movq    %r10, %rax                   /* pA0 = &A[i][0]       */
        movq    %r11, %r12                   /* pA1 = &A[i+1][0]     */
        movq    %rdi, %r15                   /* pB  = &B[0][j]       */
        leaq    (%r10,%rbx,8), %r9           /* &A[i][nk]            */

        .p2align 4
/* ---- k loop ------------------------------------------------------ */
.Lpair_k:
        vmovupd (%r15), %ymm2                /* B[k][j..j+3]         */
        vmovsd  (%rax), %xmm3                /* A[i][k]              */
        vmulsd  %xmm13, %xmm3, %xmm3         /* alpha * A[i][k]      */
        vbroadcastsd %xmm3, %ymm3
        vmovsd  (%r12), %xmm4                /* A[i+1][k]            */
        vmulsd  %xmm13, %xmm4, %xmm4
        vbroadcastsd %xmm4, %ymm4
        vmulpd  %ymm2, %ymm3, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm2, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $8, %rax
        addq    $8, %r12
        addq    %r13, %r15                   /* pB += strB           */
        cmpq    %r9, %rax
        jb      .Lpair_k

        vmovupd %ymm0, (%rdx)
        vmovupd %ymm1, (%rsi)
        addq    $32, %rdx
        addq    $32, %rsi
        addq    $32, %rdi
        jmp     .Lpair_v
.Lpair_v_done:

/* ---- scalar column tail for the pair (nj % 4 columns) ------------ */
        .p2align 4
.Lpair_t:
        cmpq    %r8, %rdx
        jae     .Lpair_t_done

        /* row i */
        movq    %r10, %rax
        movq    %rdi, %r15
        leaq    (%r10,%rbx,8), %r9
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5         /* beta * C[i][j]       */
        .p2align 4
.Lpair_tk0:
        vmovsd  (%rax), %xmm6
        vmulsd  %xmm13, %xmm6, %xmm6         /* alpha * A[i][k]      */
        vmulsd  (%r15), %xmm6, %xmm6         /* ... * B[k][j]        */
        vaddsd  %xmm6, %xmm5, %xmm5
        addq    $8, %rax
        addq    %r13, %r15
        cmpq    %r9, %rax
        jb      .Lpair_tk0
        vmovsd  %xmm5, (%rdx)

        /* row i+1 */
        movq    %r11, %rax
        movq    %rdi, %r15
        leaq    (%r11,%rbx,8), %r9
        vmovsd  (%rsi), %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        .p2align 4
.Lpair_tk1:
        vmovsd  (%rax), %xmm6
        vmulsd  %xmm13, %xmm6, %xmm6
        vmulsd  (%r15), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        addq    $8, %rax
        addq    %r13, %r15
        cmpq    %r9, %rax
        jb      .Lpair_tk1
        vmovsd  %xmm5, (%rsi)

        addq    $8, %rdx
        addq    $8, %rsi
        addq    $8, %rdi
        jmp     .Lpair_t
.Lpair_t_done:

        /* ---- next pair of rows ---------------------------------- */
        leaq    (%r11,%rbx,8), %rax          /* &A[i+2][0]           */
        movq    %rsi, %rdx                   /* &C[i+2][0]           */
        subq    $2, %r14
        cmpq    $2, %r14
        jae     .Lpair

        .p2align 4
/* ================================================================== */
/*  one odd row left?                                                  */
/* ================================================================== */
.Lodd_test:
        testq   %r14, %r14
        jz      .Ldone

.Lodd:
        movq    %rax, %r10                   /* &A[i][0]             */
        leaq    (%rdx,%r13), %r8             /* &C[i][nj]  (row end) */
        movq    %rbp, %rdi                   /* &B[0][0]             */

        .p2align 4
.Lodd_v:
        leaq    32(%rdx), %rcx
        cmpq    %r8, %rcx
        ja      .Lodd_v_done

        vmovupd (%rdx), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0         /* beta * C[i][j..j+3]  */
        movq    %r10, %rax
        movq    %rdi, %r15
        leaq    (%r10,%rbx,8), %r9
        .p2align 4
.Lodd_k:
        vmovupd (%r15), %ymm2                /* B[k][j..j+3]         */
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm13, %xmm3, %xmm3
        vbroadcastsd %xmm3, %ymm3
        vmulpd  %ymm2, %ymm3, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $8, %rax
        addq    %r13, %r15
        cmpq    %r9, %rax
        jb      .Lodd_k

        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        addq    $32, %rdi
        jmp     .Lodd_v
.Lodd_v_done:

        .p2align 4
.Lodd_t:
        cmpq    %r8, %rdx
        jae     .Ldone
        movq    %r10, %rax
        movq    %rdi, %r15
        leaq    (%r10,%rbx,8), %r9
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        .p2align 4
.Lodd_tk:
        vmovsd  (%rax), %xmm6
        vmulsd  %xmm13, %xmm6, %xmm6
        vmulsd  (%r15), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        addq    $8, %rax
        addq    %r13, %r15
        cmpq    %r9, %rax
        jb      .Lodd_tk
        vmovsd  %xmm5, (%rdx)
        addq    $8, %rdx
        addq    $8, %rdi
        jmp     .Lodd_t

/* ================================================================== */
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
