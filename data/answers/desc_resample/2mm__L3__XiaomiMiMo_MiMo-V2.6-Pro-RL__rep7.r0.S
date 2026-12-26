/*
 *  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta,
 *           double *tmp, const double *A, const double *B,
 *           const double *C, double *D);
 *
 *  System V AMD64 ABI argument locations:
 *      rdi = ni      rsi = nj      rdx = nk      rcx = nl
 *      xmm0 = alpha  xmm1 = beta
 *      r8 = tmp      r9 = A
 *      8(%rsp) = B   16(%rsp) = C  24(%rsp) = D
 *
 *  Computes:
 *      tmp(i,j) = alpha * sum_k A(i,k) * B(k,j)          (ni x nk)(nk x nj)
 *      D(i,l)   = beta*D(i,l) + sum_j tmp(i,j) * C(j,l)  (ni x nj)(nj x nl)
 *
 *  All matrices are row-major.  Vectorised with AVX (256 bit, 4 doubles),
 *  2 independent accumulators are used for 8-column blocks, a single
 *  accumulator for 4-column blocks and a scalar loop for the remainder.
 *  No memory is ever written outside tmp / D.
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
        subq    $24, %rsp
        /* stack: [rsp+0..23] scratch
         *        [rsp+24..63] saved r15..r12
         *        [rsp+64..71] saved rbx / return address
         *        [rsp+80] = B, [rsp+88] = C, [rsp+96] = D                */

        movq    %rdi, %r12              /* r12 = ni */
        movq    %rsi, %r13              /* r13 = nj */
        movq    %rdx, %r14              /* r14 = nk */
        movq    %rcx, %r15              /* r15 = nl */
        movq    %r8,  %rbx              /* rbx = tmp base */
        movq    %r9,  %rbp              /* rbp = A   base */

        vmovsd  %xmm0, (%rsp)           /* keep alpha */
        vmovsd  %xmm1, 8(%rsp)          /* keep beta  */
        vbroadcastsd (%rsp),  %ymm13    /* ymm13 = alpha,4 lanes */
        vbroadcastsd 8(%rsp), %ymm14    /* ymm14 = beta ,4 lanes */

        /* ============================================================
         *  Stage 1:  tmp = alpha * (A * B)
         * ============================================================ */
        movq    %rbx, %r8               /* r8 = &tmp[i*nj] */
        movq    %rbp, %r9               /* r9 = &A[i*nk]   */
        movq    %r12, %rdi              /* rdi = remaining rows */

.Ls1_i:
        testq   %rdi, %rdi
        jz      .Ls1_done

        xorl    %ecx, %ecx              /* j = 0 */
        movq    %r13, %rax
        subq    $8, %rax                /* rax = nj - 8  (8-wide chunk start limit) */
        movq    %r13, %r11
        subq    $4, %r11                /* r11 = nj - 4  (4-wide chunk start limit) */
        movq    80(%rsp), %r10          /* r10 = B base (constant) */

        /* ---- 8 columns at a time ------------------------------- */
.Ls1_j8:
        cmpq    %rax, %rcx
        jg      .Ls1_j4

        leaq    (%r10,%rcx,8), %rdx     /* rdx = &B[k*nj + j] */
        vxorpd  %ymm0, %ymm0, %ymm0     /* acc for columns j..j+3 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc for columns j+4..j+7 */
        xorl    %esi, %esi              /* k = 0 */
.Ls1_k8:
        cmpq    %r14, %rsi
        jge     .Ls1_k8_done
        vbroadcastsd (%r9,%rsi,8), %ymm2        /* A(i,k) */
        vmulpd  (%rdx),   %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  32(%rdx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        leaq    (%rdx,%r13,8), %rdx             /* advance one row of B */
        incq    %rsi
        jmp     .Ls1_k8
.Ls1_k8_done:
        vmulpd  %ymm13, %ymm0, %ymm0            /* scale by alpha */
        vmulpd  %ymm13, %ymm1, %ymm1
        vmovupd %ymm0, (%r8,%rcx,8)             /* tmp(i,j..j+3)   */
        vmovupd %ymm1, 32(%r8,%rcx,8)           /* tmp(i,j+4..j+7) */
        addq    $8, %rcx
        jmp     .Ls1_j8

        /* ---- 4 columns --------------------------------------- */
.Ls1_j4:
        cmpq    %r11, %rcx
        jg      .Ls1_tail

        leaq    (%r10,%rcx,8), %rdx
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %esi, %esi
.Ls1_k4:
        cmpq    %r14, %rsi
        jge     .Ls1_k4_done
        vbroadcastsd (%r9,%rsi,8), %ymm2
        vmulpd  (%rdx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        leaq    (%rdx,%r13,8), %rdx
        incq    %rsi
        jmp     .Ls1_k4
.Ls1_k4_done:
        vmulpd  %ymm13, %ymm0, %ymm0
        vmovupd %ymm0, (%r8,%rcx,8)
        addq    $4, %rcx
        /* fewer than 4 columns are left -> scalar */

        /* ---- remaining columns, one at a time ----------------- */
.Ls1_tail:
        cmpq    %r13, %rcx
        jge     .Ls1_next_i

        leaq    (%r10,%rcx,8), %rdx
        vxorpd  %xmm0, %xmm0, %xmm0
        xorl    %esi, %esi
.Ls1_kt:
        cmpq    %r14, %rsi
        jge     .Ls1_kt_done
        vmovsd  (%rdx), %xmm2                   /* B(k,j) */
        vmulsd  (%r9,%rsi,8), %xmm2, %xmm3      /* * A(i,k) */
        vaddsd  %xmm3, %xmm0, %xmm0
        leaq    (%rdx,%r13,8), %rdx
        incq    %rsi
        jmp     .Ls1_kt
.Ls1_kt_done:
        vmulsd  %xmm13, %xmm0, %xmm0            /* * alpha */
        vmovsd  %xmm0, (%r8,%rcx,8)
        incq    %rcx
        jmp     .Ls1_tail

.Ls1_next_i:
        leaq    (%r8,%r13,8), %r8              /* next tmp row */
        leaq    (%r9,%r14,8), %r9              /* next A   row */
        decq    %rdi
        jmp     .Ls1_i

.Ls1_done:
        /* ============================================================
         *  Stage 2:  D = beta * D + tmp * C
         * ============================================================ */
        movq    %rbx, %r8               /* r8  = &tmp[i*nj] */
        movq    88(%rsp), %r11          /* r11 = C base (constant) */
        movq    %r12, %rdi              /* rdi = remaining rows */
        movq    96(%rsp), %r10          /* r10 = &D[i*nl] */

.Ls2_i:
        testq   %rdi, %rdi
        jz      .Ls2_done

        xorl    %ecx, %ecx              /* l = 0 */
        movq    %r15, %rax
        subq    $8, %rax                /* rax = nl - 8 */
        movq    %r15, %r14
        subq    $4, %r14                /* r14 = nl - 4 */

        /* ---- 8 columns of D at a time ------------------------- */
.Ls2_l8:
        cmpq    %rax, %rcx
        jg      .Ls2_l4

        leaq    (%r11,%rcx,8), %rdx     /* rdx = &C[j*nl + l] */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorl    %esi, %esi              /* j = 0 */
.Ls2_j8:
        cmpq    %r13, %rsi
        jge     .Ls2_j8_done
        vbroadcastsd (%r8,%rsi,8), %ymm2        /* tmp(i,j) */
        vmulpd  (%rdx),   %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  32(%rdx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        leaq    (%rdx,%r15,8), %rdx             /* next row of C */
        incq    %rsi
        jmp     .Ls2_j8
.Ls2_j8_done:
        vmovupd (%r10,%rcx,8), %ymm3            /* D(i,l..l+3) */
        vmulpd  %ymm14, %ymm3, %ymm3            /* * beta */
        vaddpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r10,%rcx,8)

        vmovupd 32(%r10,%rcx,8), %ymm4          /* D(i,l+4..l+7) */
        vmulpd  %ymm14, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm4, %ymm4
        vmovupd %ymm4, 32(%r10,%rcx,8)

        addq    $8, %rcx
        jmp     .Ls2_l8

        /* ---- 4 columns of D ---------------------------------- */
.Ls2_l4:
        cmpq    %r14, %rcx
        jg      .Ls2_tail

        leaq    (%r11,%rcx,8), %rdx
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %esi, %esi
.Ls2_j4:
        cmpq    %r13, %rsi
        jge     .Ls2_j4_done
        vbroadcastsd (%r8,%rsi,8), %ymm2
        vmulpd  (%rdx), %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        leaq    (%rdx,%r15,8), %rdx
        incq    %rsi
        jmp     .Ls2_j4
.Ls2_j4_done:
        vmovupd (%r10,%rcx,8), %ymm3
        vmulpd  %ymm14, %ymm3, %ymm3
        vaddpd  %ymm0, %ymm3, %ymm3
        vmovupd %ymm3, (%r10,%rcx,8)
        addq    $4, %rcx
        /* fewer than 4 columns are left -> scalar */

        /* ---- remaining columns of D, one at a time ------------ */
.Ls2_tail:
        cmpq    %r15, %rcx
        jge     .Ls2_next_i

        leaq    (%r11,%rcx,8), %rdx
        vxorpd  %xmm0, %xmm0, %xmm0
        xorl    %esi, %esi
.Ls2_jt:
        cmpq    %r13, %rsi
        jge     .Ls2_jt_done
        vmovsd  (%rdx), %xmm2                   /* C(j,l) */
        vmulsd  (%r8,%rsi,8), %xmm2, %xmm3      /* * tmp(i,j) */
        vaddsd  %xmm3, %xmm0, %xmm0
        leaq    (%rdx,%r15,8), %rdx
        incq    %rsi
        jmp     .Ls2_jt
.Ls2_jt_done:
        vmovsd  (%r10,%rcx,8), %xmm3            /* D(i,l) */
        vmulsd  %xmm14, %xmm3, %xmm3            /* * beta */
        vaddsd  %xmm0, %xmm3, %xmm3
        vmovsd  %xmm3, (%r10,%rcx,8)
        incq    %rcx
        jmp     .Ls2_tail

.Ls2_next_i:
        leaq    (%r8,%r13,8), %r8              /* next tmp row */
        leaq    (%r10,%r15,8), %r10            /* next D   row */
        decq    %rdi
        jmp     .Ls2_i

.Ls2_done:
        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
