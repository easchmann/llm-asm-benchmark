/* mm3 — three chained row-major matrix products (x86-64, System V, GNU as)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G);
 *
 *      E(i,j) = sum_k A(i,k) * B(k,j)   (ni x nk)*(nk x nj) -> ni x nj
 *      F(i,j) = sum_k C(i,k) * D(k,j)   (nj x nm)*(nm x nl) -> nj x nl
 *      G(i,j) = sum_k E(i,k) * F(k,j)   (ni x nj)*(nj x nl) -> ni x nl
 *
 * Every product runs as
 *      for each row i of the destination
 *          for each group of consecutive destination columns
 *              ymm_acc = 0
 *              for k = 0 .. K-1
 *                  ymm_acc += broadcast(Left(i,k)) * Right(k, columns)
 *              store ymm_acc
 *
 * Every untouched column group restarts both the Left row pointer (at
 * Left(i,0)) and the Right pointer (at Right(0,c0)), and every row restarts
 * the Right pointer at the very beginning of Right — that is what a proper
 * matrix product requires.  Accumulators live in ymm/xmm registers, so each
 * output element is written exactly once and accumulates k in increasing
 * order with a separate multiply and a separate add (no FMA), which matches
 * a naive left-to-right C reference bit for bit.
 *
 * Column groups: 16 columns at a time (4 accumulators), then 4-column blocks
 * (1 accumulator), then 0..3 scalar columns.
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* ------------------------------------------------------------------
 * PROD \out, \kin, \col, \D, \L, \R    computes  *D = *L * *R
 *
 *   \out   register holding the number of destination rows
 *   \kin   register holding the common dimension k
 *   \col   register holding the number of columns
 *   \D \L \R   memory operands holding the three base pointers
 *
 * Register use (all caller-saved; nothing is called):
 *   r8  rows left, r9  k counter, r10 column-group counter
 *   rcx Left row base, rax Left walk (reset to rcx per group)
 *   rsi Right group base, rdx Right walk (reset to rsi per k-group)
 *   rdi destination walk (= next row base at the end of every row)
 *   ymm0..3 accumulators, ymm4 broadcast, ymm5 temp
 * ------------------------------------------------------------------ */
        .macro PROD out, kin, col, D, L, R
        movq    \D, %rdi                /* running destination pointer     */
        movq    \L, %rcx                /* Left row base                   */
        movq    \out, %r8               /* rows remaining                  */

8:      movq    \R, %rsi                /* Right base for this row         */

        /* ---- 16-column groups: four ymm accumulators ---------------- */
        movq    \col, %r10
        shrq    $4, %r10
        testq   %r10, %r10
        je      7f
6:      vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rcx, %rax              /* left  = Left[i][0]              */
        movq    %rsi, %rdx              /* right = Right[0][c0]            */
        movq    \kin, %r9
5:      vbroadcastsd (%rax), %ymm4      /* a = Left[i][k]                  */
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmovupd 96(%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    $8, %rax
        leaq    (%rdx, \col, 8), %rdx   /* next row of Right               */
        decq    %r9
        jne     5b
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm1, 32(%rdi)
        vmovupd %ymm2, 64(%rdi)
        vmovupd %ymm3, 96(%rdi)
        addq    $128, %rdi
        addq    $128, %rsi
        decq    %r10
        jne     6b
7:
        /* ---- 4-column blocks: one ymm accumulator ------------------- */
        movq    \col, %r10
        shrq    $2, %r10
        andq    $3, %r10
        testq   %r10, %r10
        je      2f
1:      vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %rax
        movq    %rsi, %rdx
        movq    \kin, %r9
0:      vbroadcastsd (%rax), %ymm4
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $8, %rax
        leaq    (%rdx, \col, 8), %rdx
        decq    %r9
        jne     0b
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %r10
        jne     1b
2:
        /* ---- scalar tail columns (0..3) ---------------------------- */
        movq    \col, %r10
        andq    $3, %r10
        testq   %r10, %r10
        je      4f
3:      vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rcx, %rax
        movq    %rsi, %rdx
        movq    \kin, %r9
9:      vbroadcastsd (%rax), %ymm4
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        addq    $8, %rax
        leaq    (%rdx, \col, 8), %rdx
        decq    %r9
        jne     9b
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %r10
        jne     3b
4:
        leaq    (%rcx, \kin, 8), %rcx   /* next row of Left                */
        decq    %r8
        jne     8b
        .endm

mm3:
        /* ------------------------- prologue ------------------------- */
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        movq    %rdi, %r12              /* ni                             */
        movq    %rsi, %r13              /* nj                             */
        movq    %rdx, %rbx              /* nk                             */
        movq    %rcx, %r14              /* nl                             */
        movq    %r8,  %r15              /* nm                             */
        movq    %r9, -48(%rbp)          /* E (spilled)                    */

        /* E = A * B,  ni x nk times nk x nj */
        PROD    %r12, %rbx, %r13, -48(%rbp), 16(%rbp), 24(%rbp)

        /* F = C * D,  nj x nm times nm x nl */
        PROD    %r13, %r15, %r14, 32(%rbp), 40(%rbp), 48(%rbp)

        /* G = E * F,  ni x nj times nj x nl */
        PROD    %r12, %r13, %r14, -48(%rbp), 32(%rbp), 56(%rbp)

        /* ------------------------- epilogue ------------------------- */
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
