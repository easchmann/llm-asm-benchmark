/* =========================================================================
 *  mm2 :  D = beta * D + alpha * ((A * B) * C)
 *
 *  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta,
 *           double *tmp, const double *A, const double *B,
 *           const double *C, double *D);
 *
 *  Row major:
 *      A   : ni x nk        B   : nk x nj      C   : nj x nl
 *      D   : ni x nl        tmp : ni x nj (scratch)
 *      element (i,j) of a matrix with c columns is at index i*c + j
 *
 *  System V AMD64 argument registers:
 *      rdi = ni   rsi = nj   rdx = nk   rcx = nl
 *      xmm0 = alpha   xmm1 = beta
 *      r8 = tmp   r9 = A
 *      16(%rbp) = B   24(%rbp) = C   32(%rbp) = D
 *
 *  frame layout (every local slot is BELOW the saved registers):
 *      -8(%rbp)   saved rbx         -48(%rbp)   ni
 *      -16(%rbp)  saved r12         -56(%rbp)   nj
 *      -24(%rbp)  saved r13         -64(%rbp)   nk
 *      -32(%rbp)  saved r14         -72(%rbp)   nl
 *      -40(%rbp)  saved r15         -80(%rbp)   tmp
 *                                    -88(%rbp)  A
 *                                    -96(%rbp)  B
 *                                    -104(%rbp) C
 *                                    -112(%rbp) D
 *                                    -120(%rbp) alpha
 *                                    -128(%rbp) beta
 * ========================================================================= */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx                    /* rbp-8                  */
        pushq   %r12                    /* rbp-16                 */
        pushq   %r13                    /* rbp-24                 */
        pushq   %r14                    /* rbp-32                 */
        pushq   %r15                    /* rbp-40                 */
        subq    $136, %rsp              /* locals live below -40  */

        /* ---- spill the arguments (never touching -8..-40) ------ */
        movq    %rdi, -48(%rbp)                 /* ni   */
        movq    %rsi, -56(%rbp)                 /* nj   */
        movq    %rdx, -64(%rbp)                 /* nk   */
        movq    %rcx, -72(%rbp)                 /* nl   */
        movq    %r8,  -80(%rbp)                 /* tmp  */
        movq    %r9,  -88(%rbp)                 /* A    */
        movq    16(%rbp), %rax
        movq    %rax, -96(%rbp)                 /* B    */
        movq    24(%rbp), %rax
        movq    %rax, -104(%rbp)                /* C    */
        movq    32(%rbp), %rax
        movq    %rax, -112(%rbp)                /* D    */
        movsd   %xmm0, -120(%rbp)               /* alpha */
        movsd   %xmm1, -128(%rbp)               /* beta  */

        /* =============================================================
         *  Phase 1 :  tmp(i,j) = alpha * sum_k A(i,k) * B(k,j)
         *    r12 = ni, r13 = nj, r14 = nk, rbx = 8*nj (B/tmp stride)
         *    r15 = i, r8 = &A[i][0], r9 = &tmp[i][0], rsi = 8*j
         * ============================================================= */
        movq    -48(%rbp), %r12         /* ni */
        movq    -56(%rbp), %r13         /* nj */
        movq    -64(%rbp), %r14         /* nk */
        movq    %r13, %rbx
        salq    $3, %rbx                /* rbx = 8*nj              */
        movq    -88(%rbp), %r8          /* &A[i][0]                */
        movq    -80(%rbp), %r9          /* &tmp[i][0]              */
        xorq    %r15, %r15              /* i = 0                   */

.Lp1_i:
        xorq    %rsi, %rsi              /* column byte offset = 0  */

        /* -------- 4 columns at a time --------------------------- */
.Lp1_j4:
        movq    %rbx, %rax
        subq    %rsi, %rax
        cmpq    $32, %rax
        jb      .Lp1_j1                 /* less than 4 columns left */
        leaq    (%r9,%rsi), %rdi        /* &tmp[i][j]               */
        movq    -96(%rbp), %rax
        leaq    (%rax,%rsi), %rdx       /* &B[0][j]                 */
        movq    %r8, %r11               /* &A[i][0]                 */
        movq    %r14, %rcx              /* k counter                */
        vxorpd  %ymm0, %ymm0, %ymm0
.Lp1_j4k:
        vbroadcastsd (%r11), %ymm4      /* A[i][k]                  */
        addq    $8, %r11
        vmovupd (%rdx), %ymm5           /* B[k][j..j+3]             */
        addq    %rbx, %rdx
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        decq    %rcx
        jnz     .Lp1_j4k
        vbroadcastsd -120(%rbp), %ymm4  /* alpha                    */
        vmulpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rsi
        jmp     .Lp1_j4

        /* -------- remaining 1..3 columns, scalar ---------------- */
.Lp1_j1:
        cmpq    %rbx, %rsi
        jae     .Lp1_inext
.Lp1_j1l:
        movq    %r8, %r11               /* &A[i][0]                 */
        movq    -96(%rbp), %rdx
        addq    %rsi, %rdx              /* &B[0][j]                 */
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r14, %rcx
.Lp1_j1k:
        vmovsd  (%r11), %xmm4
        addq    $8, %r11
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    %rbx, %rdx
        decq    %rcx
        jnz     .Lp1_j1k
        vmulsd  -120(%rbp), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9,%rsi)       /* tmp[i][j]                */
        addq    $8, %rsi
        cmpq    %rbx, %rsi
        jb      .Lp1_j1l

.Lp1_inext:
        leaq    (%r8,%r14,8), %r8       /* A row   += 8*nk          */
        addq    %rbx, %r9               /* tmp row += 8*nj          */
        incq    %r15
        cmpq    %r12, %r15
        jb      .Lp1_i

        /* =============================================================
         *  Phase 2 :  D(i,l) = beta * D(i,l) + sum_j tmp(i,j) * C(j,l)
         *    r12 = ni, r13 = nj, rbx = 8*nl (C/D stride)
         *    r15 = i, r8 = &tmp[i][0], r9 = &D[i][0], rsi = 8*l
         * ============================================================= */
        movq    -48(%rbp), %r12         /* ni */
        movq    -56(%rbp), %r13         /* nj */
        movq    -72(%rbp), %rax         /* nl */
        movq    %rax, %rbx
        salq    $3, %rbx                /* rbx = 8*nl               */
        movq    -80(%rbp), %r8          /* &tmp[i][0]               */
        movq    -112(%rbp), %r9         /* &D[i][0]                 */
        xorq    %r15, %r15              /* i = 0                    */

.Lp2_i:
        xorq    %rsi, %rsi

        /* -------- 4 columns at a time --------------------------- */
.Lp2_l4:
        movq    %rbx, %rax
        subq    %rsi, %rax
        cmpq    $32, %rax
        jb      .Lp2_l1
        leaq    (%r9,%rsi), %rdi        /* &D[i][l]                 */
        vmovupd (%rdi), %ymm0
        vbroadcastsd -128(%rbp), %ymm4  /* beta                     */
        vmulpd  %ymm4, %ymm0, %ymm0
        movq    -104(%rbp), %rdx
        addq    %rsi, %rdx              /* &C[0][l]                 */
        movq    %r8, %r11               /* &tmp[i][0]               */
        movq    %r13, %rcx              /* j counter                */
.Lp2_l4k:
        vbroadcastsd (%r11), %ymm5      /* tmp[i][j]                */
        addq    $8, %r11
        vmovupd (%rdx), %ymm4           /* C[j][l..l+3]             */
        addq    %rbx, %rdx
        vmulpd  %ymm4, %ymm5, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        decq    %rcx
        jnz     .Lp2_l4k
        vmovupd %ymm0, (%rdi)
        addq    $32, %rsi
        jmp     .Lp2_l4

        /* -------- remaining 1..3 columns, scalar ---------------- */
.Lp2_l1:
        cmpq    %rbx, %rsi
        jae     .Lp2_inext
.Lp2_l1l:
        leaq    (%r9,%rsi), %rdi        /* &D[i][l]                 */
        vmovsd  (%rdi), %xmm0
        vmulsd  -128(%rbp), %xmm0, %xmm0
        movq    -104(%rbp), %rdx
        addq    %rsi, %rdx              /* &C[0][l]                 */
        movq    %r8, %r11
        movq    %r13, %rcx
.Lp2_l1k:
        vmovsd  (%r11), %xmm5
        addq    $8, %r11
        vmulsd  (%rdx), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        addq    %rbx, %rdx
        decq    %rcx
        jnz     .Lp2_l1k
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rsi
        cmpq    %rbx, %rsi
        jb      .Lp2_l1l

.Lp2_inext:
        movq    -56(%rbp), %rax
        leaq    (%r8,%rax,8), %r8       /* tmp row += 8*nj          */
        addq    %rbx, %r9               /* D row   += 8*nl          */
        incq    %r15
        cmpq    %r12, %r15
        jb      .Lp2_i

        vzeroupper
        addq    $136, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
