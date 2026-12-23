/* mm2.S
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 *   tmp[ni x nj] = alpha * A[ni x nk] * B[nk x nj]
 *   D  [ni x nl] = beta  * D[ni x nl] + tmp[ni x nj] * C[nj x nl]
 *
 * All matrices are row major, none overlap, ni,nj,nk,nl >= 1.
 *
 * Registers
 *   rbx = ni      rbp = nj      r15 = nk (later nl)
 *   r12 = B base  r13 = C base  r14 = D base
 *   %r8/%r9 = tmp/A base (parameters, kept intact)
 *   ymm15 = alpha broadcast, ymm14 = beta broadcast
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* System V:  ni=%rdi nj=%rsi nk=%rdx nl=%rcx
         *            alpha=%xmm0 beta=%xmm1
         *            tmp=%r8 A=%r9
         *            B=8(entry) C=16(entry) D=24(entry)          */
        movq    56(%rsp), %r12          /* B */
        movq    64(%rsp), %r13          /* C */
        movq    72(%rsp), %r14          /* D */

        movq    %rdi, %rbx              /* ni */
        movq    %rsi, %rbp              /* nj */
        movq    %rdx, %r15              /* nk */

        subq    $16, %rsp               /* scratch frame */
        movq    %rcx, (%rsp)            /* nl */

        vbroadcastsd %xmm0, %ymm15      /* alpha */
        vbroadcastsd %xmm1, %ymm14      /* beta  */

/* =====================================================================
 *  pass 1 :  tmp = alpha * A * B
 * ===================================================================== */
        movq    %r8, %rax               /* tmp row pointer (per i) */
        movq    %r9, %rdx               /* A row pointer   (per i) */
        xorl    %edi, %edi              /* i = 0 */

        .p2align 4
.Lmm2_i1:
        /* --- zero the i-th row of tmp ------------------------------ */
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rbp, %r11
        andq    $-4, %r11               /* vector element count */
        je      .Lmm2_zero_tail
        xorl    %esi, %esi
        .p2align 4
.Lmm2_zero_vec:
        vmovupd %ymm1, (%rax,%rsi,8)
        addq    $4, %rsi
        cmpq    %r11, %rsi
        jb      .Lmm2_zero_vec
.Lmm2_zero_tail:
        cmpq    %rbp, %r11
        jae     .Lmm2_zero_done
.Lmm2_zero_scal:
        vmovsd  %xmm1, (%rax,%r11,8)
        addq    $1, %r11
        cmpq    %rbp, %r11
        jb      .Lmm2_zero_scal
.Lmm2_zero_done:

        /* --- k loop : tmp[i][*] += alpha*A[i][k]*B[k][*] ----------- */
        movq    %r12, %rcx              /* B row pointer (per k) */
        xorl    %r10d, %r10d            /* k = 0 */
        .p2align 4
.Lmm2_k1:
        vbroadcastsd (%rdx,%r10,8), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0    /* v = alpha * A[i][k] */

        movq    %rbp, %r11
        andq    $-4, %r11
        je      .Lmm2_acc1_tail
        xorl    %esi, %esi
        .p2align 4
.Lmm2_acc1_vec:
        vmovupd (%rcx,%rsi,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rax,%rsi,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rax,%rsi,8)
        addq    $4, %rsi
        cmpq    %r11, %rsi
        jb      .Lmm2_acc1_vec
.Lmm2_acc1_tail:
        cmpq    %rbp, %r11
        jae     .Lmm2_k1_next
.Lmm2_acc1_scal:
        vmovsd  (%rcx,%r11,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rax,%r11,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rax,%r11,8)
        addq    $1, %r11
        cmpq    %rbp, %r11
        jb      .Lmm2_acc1_scal
.Lmm2_k1_next:
        addq    $1, %r10
        leaq    (%rcx,%rbp,8), %rcx     /* next row of B */
        cmpq    %r15, %r10              /* k < nk */
        jb      .Lmm2_k1

        leaq    (%rax,%rbp,8), %rax     /* next row of tmp */
        leaq    (%rdx,%r15,8), %rdx     /* next row of A   */
        addq    $1, %rdi
        cmpq    %rbx, %rdi              /* i < ni */
        jb      .Lmm2_i1

/* =====================================================================
 *  pass 2 :  D = beta * D + tmp * C
 * ===================================================================== */
        movq    (%rsp), %r15            /* r15 = nl */

        movq    %r14, %rdi              /* D row pointer (per i) */
        movq    %r8, %rax               /* tmp row pointer (per i) */
        xorl    %r12d, %r12d            /* i = 0 */

        .p2align 4
.Lmm2_i2:
        /* --- scale i-th row of D with beta ------------------------- */
        movq    %r15, %r11
        andq    $-4, %r11
        je      .Lmm2_beta_tail
        xorl    %esi, %esi
        .p2align 4
.Lmm2_beta_vec:
        vmovupd (%rdi,%rsi,8), %ymm1
        vmulpd  %ymm14, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rsi,8)
        addq    $4, %rsi
        cmpq    %r11, %rsi
        jb      .Lmm2_beta_vec
.Lmm2_beta_tail:
        cmpq    %r15, %r11
        jae     .Lmm2_beta_done
.Lmm2_beta_scal:
        vmovsd  (%rdi,%r11,8), %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%r11,8)
        addq    $1, %r11
        cmpq    %r15, %r11
        jb      .Lmm2_beta_scal
.Lmm2_beta_done:

        /* --- k loop : D[i][*] += tmp[i][k] * C[k][*] --------------- */
        movq    %r13, %rdx              /* C row pointer (per k) */
        xorl    %r9d, %r9d              /* k = 0 */
        .p2align 4
.Lmm2_k2:
        vbroadcastsd (%rax,%r9,8), %ymm0    /* v = tmp[i][k] */

        movq    %r15, %r11
        andq    $-4, %r11
        je      .Lmm2_acc2_tail
        xorl    %esi, %esi
        .p2align 4
.Lmm2_acc2_vec:
        vmovupd (%rdx,%rsi,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rdi,%rsi,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rsi,8)
        addq    $4, %rsi
        cmpq    %r11, %rsi
        jb      .Lmm2_acc2_vec
.Lmm2_acc2_tail:
        cmpq    %r15, %r11
        jae     .Lmm2_k2_next
.Lmm2_acc2_scal:
        vmovsd  (%rdx,%r11,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rdi,%r11,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%r11,8)
        addq    $1, %r11
        cmpq    %r15, %r11
        jb      .Lmm2_acc2_scal
.Lmm2_k2_next:
        addq    $1, %r9
        leaq    (%rdx,%r15,8), %rdx     /* next row of C */
        cmpq    %rbp, %r9               /* k < nj */
        jb      .Lmm2_k2

        leaq    (%rdi,%r15,8), %rdi     /* next row of D   */
        leaq    (%rax,%rbp,8), %rax     /* next row of tmp */
        addq    $1, %r12
        cmpq    %rbx, %r12              /* i < ni */
        jb      .Lmm2_i2

/* =====================================================================
 *  epilogue
 * ===================================================================== */
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
