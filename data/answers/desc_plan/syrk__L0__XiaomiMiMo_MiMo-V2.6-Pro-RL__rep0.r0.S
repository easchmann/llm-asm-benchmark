/*
 * syrk  --  C = alpha * A * A' (lower triangle only) + beta * C
 *
 *   void syrk(long n, long m, double alpha, double beta,
 *             double *C, const double *A);
 *
 * C is n x n, A is n x m, both row-major.  Only C[i][j] with j <= i
 * is read/modified; everything above the diagonal is left untouched.
 *
 * System V AMD64 ABI arguments:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * No function is called and no stack slot is used.
 *
 * Register allocation
 * -------------------
 *  rdi  = rows still to process (n, counted down)
 *  rsi  = sA   = 8*m            (row stride of A, also the k-loop bound)
 *  r15  = sC   = 8*n            (row stride of C)
 *  rbx  = Abase = &A[0][0]
 *  rdx  = pC_i  = &C[i][0]
 *  r8   = pCe_i = &C[i][i+1]    (end of the *valid* part of the row)
 *  rcx  = pA_i  = &A[i][0]
 *  r10  = pC_j  = &C[i][j0]     (start of the current column chunk)
 *  r11  = pA_j0 = &A[j0][0]     (start of the current column chunk)
 *  r12,r13,r14 = &A[j0+1][0], &A[j0+2][0], &A[j0+3][0]   (chunk only)
 *  r9   = scratch
 *  rax  = 8*k   (byte offset into the current k iteration)
 *  xmm0 = alpha, xmm1 = beta   (kept for the whole function)
 *  ymm4 = [alpha]*4, ymm5 = [beta]*4
 *  ymm6 = chunk accumulator, ymm2/ymm3/ymm7 = temps
 *
 * The C row is scaled by beta first and then receives the m accumulated
 * contributions, exactly as the C reference does; every multiply is done
 * separately from the following add (no FMA) so the rounding sequence is
 * identical to a reference compiled without FP contraction.
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- fixed state, computed once ---- */
        shlq    $3, %rsi                    /* rsi = sA = 8*m                */
        leaq    (,%rdi,8), %r15             /* r15 = sC = 8*n                */
        movq    %rcx, %rbx                  /* rbx = &A[0][0]                */
        leaq    8(%rdx), %r8                /* r8  = &C[0][1] (row 0 end)    */
        vbroadcastsd %xmm1, %ymm5           /* ymm5 = [beta] x 4             */
        vbroadcastsd %xmm0, %ymm4           /* ymm4 = [alpha] x 4            */
        /* rdi = n = number of rows still to process                          */

        /*********************************************************************/
        .Lrow:                              /* for i = 0 .. n-1              */
        movq    %rdx, %r10                  /* pC_j = &C[i][0]               */
        movq    %rbx, %r11                  /* pA_j0 = &A[0][0] (restart)    */

        /* ---------- chunks of 4 columns ---------- */
        movq    %r8, %r9
        subq    $32, %r9                    /* last pC_j that fits 4 doubles */
        cmpq    %r9, %r10
        ja      .L2chk                      /* fewer than 4 columns left     */
.L4:
        vmovupd (%r10), %ymm6
        vmulpd  %ymm5, %ymm6, %ymm6         /* acc = beta * C[i][j0..j0+3]   */
        leaq    (%r11,%rsi), %r12           /* &A[j0+1][0]                   */
        leaq    (%r12,%rsi), %r13           /* &A[j0+2][0]                   */
        leaq    (%r13,%rsi), %r14           /* &A[j0+3][0]                   */
        xorl    %eax, %eax                  /* byte offset 8*k               */
.L4k:                                       /* for k = 0 .. m-1              */
        vbroadcastsd (%rcx,%rax), %ymm3     /* A[i][k] in every lane         */
        vmulpd  %ymm4, %ymm3, %ymm3         /* alpha * A[i][k]               */
        vmovsd  (%r11,%rax), %xmm2
        vmovhpd (%r12,%rax), %xmm2, %xmm2   /* [A[j0][k], A[j0+1][k]]        */
        vmovsd  (%r13,%rax), %xmm7
        vmovhpd (%r14,%rax), %xmm7, %xmm7   /* [A[j0+2][k], A[j0+3][k]]      */
        vinsertf128 $1, %xmm7, %ymm2, %ymm2 /* column k of rows j0..j0+3     */
        vmulpd  %ymm3, %ymm2, %ymm2         /* alpha*A[i][k]*A[j][k]         */
        vaddpd  %ymm2, %ymm6, %ymm6
        addq    $8, %rax
        cmpq    %rsi, %rax
        jb      .L4k
        vmovupd %ymm6, (%r10)               /* only the 4 valid columns      */
        addq    $32, %r10
        leaq    (%r11,%rsi,4), %r11         /* next 4 rows of A              */
        cmpq    %r9, %r10
        jbe     .L4

        /* ---------- chunk of 2 columns ---------- */
.L2chk:
        movq    %r8, %r9
        subq    %r10, %r9                   /* remaining bytes               */
        cmpq    $16, %r9
        jb      .L1chk
        vmovupd (%r10), %xmm6
        vmulpd  %xmm5, %xmm6, %xmm6         /* acc = beta * C[i][j0..j0+1]   */
        leaq    (%r11,%rsi), %r12
        xorl    %eax, %eax
.L2k:
        vmovddup (%rcx,%rax), %xmm3         /* [A[i][k], A[i][k]]            */
        vmulpd  %xmm4, %xmm3, %xmm3
        vmovsd  (%r11,%rax), %xmm2
        vmovhpd (%r12,%rax), %xmm2, %xmm2
        vmulpd  %xmm3, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm6, %xmm6
        addq    $8, %rax
        cmpq    %rsi, %rax
        jb      .L2k
        vmovupd %xmm6, (%r10)               /* only the 2 valid columns      */
        addq    $16, %r10
        leaq    (%r11,%rsi,2), %r11

        /* ---------- chunk of 1 column ---------- */
.L1chk:
        movq    %r8, %r9
        subq    %r10, %r9
        testq   %r9, %r9
        jz      .Lrowd
        vmulsd  (%r10), %xmm1, %xmm6        /* acc = beta * C[i][j]          */
        xorl    %eax, %eax
.L1k:
        vmulsd  (%rcx,%rax), %xmm0, %xmm2   /* alpha * A[i][k]               */
        vmulsd  (%r11,%rax), %xmm2, %xmm2   /* * A[j][k]                     */
        vaddsd  %xmm2, %xmm6, %xmm6
        addq    $8, %rax
        cmpq    %rsi, %rax
        jb      .L1k
        vmovsd  %xmm6, (%r10)

        /* ---------- next row ---------- */
.Lrowd:
        addq    %r15, %rdx                  /* pC_i  += sC                   */
        addq    %rsi, %rcx                  /* pA_i  += sA                   */
        leaq    8(%r8,%r15), %r8            /* pCe_i += sC + 8               */
        decq    %rdi
        jnz     .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   syrk, .-syrk

        .section  .note.GNU-stack,"",@progbits
