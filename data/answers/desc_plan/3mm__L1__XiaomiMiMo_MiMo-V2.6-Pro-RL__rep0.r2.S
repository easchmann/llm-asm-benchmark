/* mm3 — three chained row-major matrix products (x86-64, System V, GNU as)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G);
 *
 *      E(i,j) = sum_k A(i,k)*B(k,j)   (ni x nk) * (nk x nj) -> ni x nj
 *      F(i,j) = sum_k C(i,k)*D(k,j)   (nj x nm) * (nm x nl) -> nj x nl
 *      G(i,j) = sum_k E(i,k)*F(k,j)   (ni x nj) * (nj x nl) -> ni x nl
 *
 * Each product is executed as
 *
 *      for each row i of the destination
 *          for each group of consecutive destination columns c0
 *              acc = 0
 *              for k = 0 .. K-1
 *                  acc += broadcast( Left(i,k) ) * Right(k, c0 ...)
 *              store acc
 *          end
 *      end
 *
 * The k loop accumulates in a register in increasing order of k with a
 * SEPARATE multiply and a separate add (no FMA), so every output element is
 * rounded exactly like a naive left-to-right scalar reference.
 *
 * Column groups: 16 columns at a time (4 ymm accumulators), then 4-column
 * blocks (1 ymm accumulator), then 0..3 columns in scalar form.
 *
 * All loads/stores are unaligned (vmovupd / vmovsd), nothing is called, no
 * AVX-512, all arithmetic is AVX 256-bit packed doubles (SSE2 subset for the
 * scalar tail).
 *
 * Prologue/epilogue save the callee-saved registers used; the sizes live in
 * r12 (ni), r13 (nj), rbx (nk), r14 (nl), r15 (nm), and E is spilled once to
 * -48(%rbp).  The remaining stack arguments are addressed through rbp:
 *      A = 16(%rbp), B = 24(%rbp), F = 32(%rbp),
 *      C = 40(%rbp), D = 48(%rbp), G = 56(%rbp).
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* ------------------------------------------------------------------
 * PROD \nrow, \ncom, \ncol, \D, \L, \R     computes   *D = *L * *R
 *
 *  \nrow  register : number of rows of the destination
 *  \ncom  register : number of k iterations (cols of Left / rows of Right)
 *  \ncol  register : number of columns of the destination (and of Right)
 *  \D     memory   : destination base pointer
 *  \L     memory   : Left base pointer
 *  \R     memory   : Right base pointer
 *
 *  rdi  walking destination pointer (monotone over columns and rows)
 *  r11  Right block base for the current row (reset to \R every row)
 *  rdx  Right walk pointer (reset to r11 in each column block)
 *  rcx  Left row base (advances 8*\ncom per destination row)
 *  rax  Left walk pointer (reset to rcx in each column block)
 *  r9   k counter, r10 column-block counter, r8 row counter, rsi scratch
 * ------------------------------------------------------------------ */
        .macro  PROD nrow, ncom, ncol, D, L, R

        movq    \D, %rdi              /* walking destination pointer      */
        movq    \L, %rcx              /* Left row base                    */
        movq    \nrow, %r8            /* destination rows remaining       */

8:      movq    \R, %rsi              /* Right base for this row          */

        /* ---- 16-column blocks: four ymm accumulators ---------------- */
        movq    \ncol, %r10
        shrq    $4, %r10
        testq   %r10, %r10
        je      7f
6:      vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rcx, %rax            /* left  = Left[i][0]               */
        movq    %rsi, %rdx            /* right = Right[0][c0]             */
        movq    \ncom, %r9            /* k counter                        */
5:      vbroadcastsd (%rax), %ymm4    /* a = Left[i][k], replicated 4x    */
        vmovupd      (%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd     32(%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd     64(%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd     96(%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $8, %rax
        leaq    (%rdx, \ncol, 8), %rdx /* next row of Right               */
        decq    %r9
        jne     5b
        vmovupd %ymm0,      (%rdi)
        vmovupd %ymm1,  32(%rdi)
        vmovupd %ymm2,  64(%rdi)
        vmovupd %ymm3,  96(%rdi)
        addq    $128, %rdi             /* 16 columns written              */
        addq    $128, %rsi             /* 16 columns further into Right    */
        decq    %r10
        jne     6b
7:

        /* ---- 4-column blocks: one ymm accumulator ------------------ */
        movq    \ncol, %r10
        shrq    $2, %r10
        andq    $3, %r10
        testq   %r10, %r10
        je      2f
1:      vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %rax
        movq    %rsi, %rdx
        movq    \ncom, %r9
0:      vbroadcastsd (%rax), %ymm4
        vmovupd      (%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $8, %rax
        leaq    (%rdx, \ncol, 8), %rdx
        decq    %r9
        jne     0b
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi              /* 4 columns written               */
        addq    $32, %rsi
        decq    %r10
        jne     1b
2:

        /* ---- scalar tail columns (0..3) --------------------------- */
        movq    \ncol, %r10
        andq    $3, %r10
        testq   %r10, %r10
        je      4f
3:      vxorpd  %ymm0, %ymm0, %ymm0    /* scalar acc is in xmm0          */
        movq    %rcx, %rax
        movq    %rsi, %rdx
        movq    \ncom, %r9
9:      vbroadcastsd (%rax), %ymm4     /* a in xmm4 (low lane)           */
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        addq    $8, %rax
        leaq    (%rdx, \ncol, 8), %rdx
        decq    %r9
        jne     9b
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi               /* 1 column written                */
        addq    $8, %rsi
        decq    %r10
        jne     3b
4:

        /* rdi advanced exactly 8*\ncol for the row; rcx advances to the
           next row of Left, r8 counts destination rows.                  */
        leaq    (%rcx, \ncom, 8), %rcx /* next row of Left                */
        decq    %r8
        jne     8b
        .endm

mm3:
        /* -------------------------- prologue ------------------------ */
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* also reserve slot at -48(%rbp) */

        movq    %rdi, %r12              /* ni                            */
        movq    %rsi, %r13              /* nj                            */
        movq    %rdx, %rbx              /* nk                            */
        movq    %rcx, %r14              /* nl                            */
        movq    %r8,  %r15              /* nm                            */
        movq    %r9, -48(%rbp)          /* E (spilled, used in phases 1&3)*/

        /* ---- E = A * B : rows ni, k = nk, columns nj --------------- */
        /*      dest = E (-48), left = A (16), right = B (24)           */
        PROD    %r12, %rbx, %r13, -48(%rbp), 16(%rbp), 24(%rbp)

        /* ---- F = C * D : rows nj, k = nm, columns nl --------------- */
        /*      dest = F (32),  left = C (40), right = D (48)           */
        PROD    %r13, %r15, %r14, 32(%rbp), 40(%rbp), 48(%rbp)

        /* ---- G = E * F : rows ni, k = nj, columns nl --------------- */
        /*      dest = G (56), left = E (-48), right = F (32)           */
        PROD    %r12, %r13, %r14, 56(%rbp), -48(%rbp), 32(%rbp)

        /* -------------------------- epilogue ------------------------ */
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
