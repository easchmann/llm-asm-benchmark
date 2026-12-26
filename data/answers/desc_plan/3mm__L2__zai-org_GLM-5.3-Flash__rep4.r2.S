/* void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * G = (A*B)*(C*D):
 *   Phase 1: E = A*B   (ni x nk)*(nk x nj) -> ni x nj, contraction over k
 *   Phase 2: F = C*D   (nj x nm)*(nm x nl) -> nj x nl, contraction over m
 *   Phase 3: G = E*F   (ni x nj)*(nj x nl) -> ni x nl, contraction over j
 *
 * GNU as, AT&T syntax, x86-64 SysV. Purely scalar double arithmetic
 * (SSE2/AVX scalar ops) -- no packed-vector paths.
 */

        .text
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Register args: ni=rdi nj=rsi nk=rdx nl=rcx nm=r8 E=r9
         * Stack args (entry rsp): A=+8 B=+16 F=+24 C=+32 D=+40 G=+48
         * After 6 pushes:         A=+56 B=+64 F=+72 C=+80 D=+88 G=+96
         */
        movq    %rsi, %rbx              /* rbx = nj (long-lived)  */
        movq    %rcx, %r12              /* r12 = nl (long-lived)  */
        movq    %r9,  %r13              /* r13 = E  (long-lived)  */
        movq    %rdi, %rbp              /* rbp = ni (long-lived)  */

/* ================= Phase 1: E = A * B ================= */
        movq    56(%rsp), %r14          /* r14 = A (running row)  */
        movq    64(%rsp), %r15          /* r15 = B                */
        movq    %r13, %r10              /* r10 = E (running row)  */
        /* rdi = ni (rows), rdx = nk (contraction bound); r8 (nm) parked */
.Lp1row:
        xorl    %esi, %esi              /* j = 0 */
.Lp1col:
        cmpq    %rbx, %rsi
        jae     .Lp1rowdone
        pxor    %xmm0, %xmm0            /* acc = 0 */
        movq    %r14, %rcx              /* rcx = &(A[i][0]) */
        leaq    (%r15,%rsi,8), %r11     /* r11 = &B[0][j]   */
        xorl    %r9d, %r9d              /* k = 0 */
.Lp1dot:
        vmovsd  (%rcx), %xmm1           /* A[i][k] */
        vmulsd  (%r11), %xmm1, %xmm1    /* * B[k][j] */
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rcx                /* next A element */
        leaq    (%r11,%rbx,8), %r11     /* next B row (stride nj*8) */
        incq    %r9
        cmpq    %rdx, %r9
        jb      .Lp1dot
        vmovsd  %xmm0, (%r10,%rsi,8)    /* E[i][j] */
        incq    %rsi
        jmp     .Lp1col
.Lp1rowdone:
        leaq    (%r10,%rbx,8), %r10     /* advance E row by nj*8 */
        leaq    (%r14,%rdx,8), %r14     /* advance A row by nk*8 */
        decq    %rdi
        jne     .Lp1row

/* ================= Phase 2: F = C * D ================= */
        movq    72(%rsp), %r10          /* r10 = F (running row)  */
        movq    80(%rsp), %r14          /* r14 = C (running row)  */
        movq    88(%rsp), %r15          /* r15 = D                */
        movq    %rbx, %rdi              /* rows = nj              */
        /* r8 = nm (contraction bound), r12 = nl (column bound) */
.Lp2row:
        xorl    %esi, %esi              /* l = 0 */
.Lp2col:
        cmpq    %r12, %rsi
        jae     .Lp2rowdone
        pxor    %xmm0, %xmm0
        movq    %r14, %rcx              /* rcx = &(C[j][0]) */
        leaq    (%r15,%rsi,8), %r11     /* r11 = &D[0][l]   */
        xorl    %r9d, %r9d              /* m = 0 */
.Lp2dot:
        vmovsd  (%rcx), %xmm1           /* C[j][m] */
        vmulsd  (%r11), %xmm1, %xmm1    /* * D[m][l] */
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rcx                /* next C element */
        leaq    (%r11,%r12,8), %r11     /* next D row (stride nl*8) */
        incq    %r9
        cmpq    %r8, %r9
        jb      .Lp2dot
        vmovsd  %xmm0, (%r10,%rsi,8)    /* F[j][l] */
        incq    %rsi
        jmp     .Lp2col
.Lp2rowdone:
        leaq    (%r10,%r12,8), %r10     /* advance F row by nl*8 */
        leaq    (%r14,%r8,8), %r14      /* advance C row by nm*8 */
        decq    %rdi
        jne     .Lp2row

/* ================= Phase 3: G = E * F ================= */
        movq    96(%rsp), %r10          /* r10 = G (running row)  */
        movq    72(%rsp), %r15          /* r15 = F                */
        movq    %rbp, %rdi              /* rows = ni              */
        /* rbx = nj (contraction bound), r12 = nl (column bound),
         * r13 = E (running row) */
.Lp3row:
        xorl    %esi, %esi              /* l = 0 */
.Lp3col:
        cmpq    %r12, %rsi
        jae     .Lp3rowdone
        pxor    %xmm0, %xmm0
        movq    %r13, %rcx              /* rcx = &(E[i][0]) */
        leaq    (%r15,%rsi,8), %r11     /* r11 = &F[0][l]   */
        xorl    %r9d, %r9d              /* j = 0 */
.Lp3dot:
        vmovsd  (%rcx), %xmm1           /* E[i][j] */
        vmulsd  (%r11), %xmm1, %xmm1    /* * F[j][l] */
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rcx                /* next E element */
        leaq    (%r11,%r12,8), %r11     /* next F row (stride nl*8) */
        incq    %r9
        cmpq    %rbx, %r9
        jb      .Lp3dot
        vmovsd  %xmm0, (%r10,%rsi,8)    /* G[i][l] */
        incq    %rsi
        jmp     .Lp3col
.Lp3rowdone:
        leaq    (%r10,%r12,8), %r10     /* advance G row by nl*8 */
        leaq    (%r13,%rbx,8), %r13     /* advance E row by nj*8 */
        decq    %rdi
        jne     .Lp3row

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3
