/* heat3d(tsteps, n, A, B) — x86-64 System V, GNU as, AT&T syntax.
   rdi = tsteps, rsi = n, rdx = A, rcx = B.

   The k-inner loop is vectorized with AVX (4 doubles per iteration) with a
   scalar tail for the remainder.  Each lane performs exactly the same
   sequence of floating point operations as the scalar C expression, so the
   results are bit-identical to the naive loop:

       term_a = 0.125 * ((A[i+1] - 2.0*A[i]) + A[i-1])
       term_b = 0.125 * ((A[j+1] - 2.0*A[j]) + A[j-1])
       term_c = 0.125 * ((A[k+1] - 2.0*A[k]) + A[k-1])
       dst    = ((term_a + term_b) + term_c) + A[i][j][k]
*/

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
.Ltime_loop:
    UPDATE  %rdx, %rcx          /* B interior <- A */
    UPDATE  %rcx, %rdx          /* A interior <- B */
    decq    %rdi
    jnz     .Ltime_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/*
 * UPDATE src, dst
 * Computes dst[i][j][k] for all interior (i,j,k) from src.
 * \src and \dst are registers holding the base pointers; they are only
 * needed at entry, so they are pushed/popped to preserve them.
 */
.macro  UPDATE src, dst
    pushq   \src
    pushq   \dst

    movq    %rsi, %r13              /* n */
    movq    %r13, %r12
    imulq   %r13, %r12              /* n*n */
    shlq    $3, %r12                /* plane stride bytes: 8*n^2 */
    movq    %r13, %rbp
    shlq    $3, %rbp                /* row stride bytes: 8*n */

    movq    %r12, %r11
    negq    %r11                    /* -plane stride (for src[i-1]) */
    movq    %rbp, %r9
    negq    %r9                     /* -row stride   (for src[j-1]) */
    movq    %rbp, %r10              /* +row stride   (for src[j+1]) */

    /* rbx = &src[((1*n)+1)*n + 1]   == &src[1][1][1] */
    leaq    (\src,%r12), %rbx
    addq    %rbp, %rbx
    addq    $8, %rbx
    /* r14 = &dst[1][1][1] */
    leaq    (\dst,%r12), %r14
    addq    %rbp, %r14
    addq    $8, %r14

    vbroadcastsd    .LCtwo(%rip), %ymm8        /* 2.0   */
    vbroadcastsd    .LCeighth(%rip), %ymm9     /* 0.125 */

    movq    %r13, %r8
    subq    $2, %r8                 /* number of i iterations: n-2 */
.Li\@:
    movq    %r13, %rcx
    subq    $2, %rcx                /* number of j iterations: n-2 */
.Lj\@:
    pushq   %rbx                    /* save (i,j) base pointers */
    pushq   %r14

    /* ---- inner k loop, k = 1 .. n-2 (cnt = n-2 values) ---- */
    movq    %r13, %rax
    subq    $2, %rax                /* cnt = n-2 */
    movq    %rax, %r15
    andq    $-4, %r15               /* vector iteration count */
    leaq    (%rbx,%r15,8), %r15     /* end pointer for vector loop */
    andq    $3, %rax                /* scalar tail count */

    jmp     .Lchk\@
.Lv\@:
    vmovupd (%rbx), %ymm0           /* c       = src[i][j][k .. k+3]     */
    vmovupd 8(%rbx), %ymm1          /* c_{k+1} = src[i][j][k+1 .. k+4]   */
    vmovupd -8(%rbx), %ymm2         /* c_{k-1} = src[i][j][k-1 .. k+2]   */
    vmulpd  %ymm8, %ymm0, %ymm3     /* 2*c */
    vsubpd  %ymm3, %ymm1, %ymm3     /* c_{k+1} - 2*c */
    vaddpd  %ymm2, %ymm3, %ymm3     /* + c_{k-1} */
    vmulpd  %ymm9, %ymm3, %ymm3     /* term_k = 0.125*(...) */

    vmovupd (%rbx,%r12), %ymm1      /* src[i+1][j][k..k+3] */
    vmovupd (%rbx,%r11), %ymm2      /* src[i-1][j][k..k+3] */
    vmulpd  %ymm8, %ymm0, %ymm4     /* 2*c */
    vsubpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1     /* term_i */

    vmovupd (%rbx,%r10), %ymm2      /* src[i][j+1][k..k+3] */
    vmovupd (%rbx,%r9),  %ymm4      /* src[i][j-1][k..k+3] */
    vmulpd  %ymm8, %ymm0, %ymm5     /* 2*c */
    vsubpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm9, %ymm2, %ymm2     /* term_j */

    vaddpd  %ymm2, %ymm1, %ymm1     /* term_i + term_j */
    vaddpd  %ymm3, %ymm1, %ymm1     /* + term_k */
    vaddpd  %ymm0, %ymm1, %ymm1     /* + c */
    vmovupd %ymm1, (%r14)

.Lchk\@:
    addq    $32, %rbx
    addq    $32, %r14
    cmpq    %r15, %rbx
    jb      .Lv\@

    /* ---- scalar tail: remaining (cnt & 3) elements ---- */
    testq   %rax, %rax
    je      .Lkdone\@
.Ls\@:
    vmovsd  (%rbx), %xmm0           /* c */
    vmulpd  %xmm8, %xmm0, %xmm5     /* 2*c */

    vmovsd  8(%rbx), %xmm6          /* c_{k+1} */
    vmovsd  -8(%rbx), %xmm7         /* c_{k-1} */
    vsubsd  %xmm5, %xmm6, %xmm6
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm9, %xmm6, %xmm6     /* term_k */

    vmovsd  (%rbx,%r12), %xmm1      /* src[i+1][j][k] */
    vmovsd  (%rbx,%r11), %xmm2      /* src[i-1][j][k] */
    vsubsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1     /* term_i */

    vmovsd  (%rbx,%r10), %xmm3      /* src[i][j+1][k] */
    vmovsd  (%rbx,%r9),  %xmm4      /* src[i][j-1][k] */
    vsubsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm9, %xmm3, %xmm3     /* term_j */

    vaddsd  %xmm3, %xmm1, %xmm1     /* term_i + term_j */
    vaddsd  %xmm6, %xmm1, %xmm1     /* + term_k */
    vaddsd  %xmm0, %xmm1, %xmm1     /* + c */
    vmovsd  %xmm1, (%r14)

    addq    $8, %rbx
    addq    $8, %r14
    decq    %rax
    jnz     .Ls\@
.Lkdone\@:
    /* restore (i,j) base pointers and advance j by one row */
    popq    %r14
    popq    %rbx
    addq    %rbp, %r14
    addq    %rbp, %rbx
    decq    %rcx
    jnz     .Lj\@

    /* end of row i: rbx == &src[i][n-1][1]; advance to &src[i+1][1][1] */
    leaq    (%rbx,%rbp,2), %rbx
    leaq    (%r14,%rbp,2), %r14
    decq    %r8
    jnz     .Li\@

    popq    \dst
    popq    \src
.endm

    .section .rodata
    .p2align 5
.LCtwo:
    .double 2.0, 2.0, 2.0, 2.0
.LCeighth:
    .double 0.125, 0.125, 0.125, 0.125
