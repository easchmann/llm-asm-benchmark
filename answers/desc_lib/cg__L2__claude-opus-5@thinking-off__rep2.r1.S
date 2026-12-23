/* Conjugate gradient for the 7-point Laplacian on an nx x ny x nz grid.
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work);
 *
 * Registers on entry:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x,
 *   16(%rbp) = work  (after prologue)
 *
 * work layout (n = nx*ny*nz doubles each):
 *   r  = work
 *   p  = work + n
 *   Ap = work + 2n
 */

        .text
        .globl  cg
        .type   cg,@function

/* ---- stack slots (relative to %rbp) ---- */
        .set    S_NX,   -8
        .set    S_NY,   -16
        .set    S_NZ,   -24
        .set    S_N,    -32          /* nx*ny*nz */
        .set    S_NYZ,  -40          /* ny*nz */
        .set    S_ITERS,-48
        .set    S_B,    -56
        .set    S_X,    -64
        .set    S_R,    -72
        .set    S_P,    -80
        .set    S_AP,   -88
        .set    S_RR,   -96          /* r^T r (double) */
        .set    S_ALPHA,-104
        .set    S_FRAME,160

cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $S_FRAME, %rsp

        movq    16(%rbp), %rax          /* work */

        movq    %rdi, S_NX(%rbp)
        movq    %rsi, S_NY(%rbp)
        movq    %rdx, S_NZ(%rbp)
        movq    %rcx, S_ITERS(%rbp)
        movq    %r8,  S_B(%rbp)
        movq    %r9,  S_X(%rbp)

        movq    %rsi, %r10
        imulq   %rdx, %r10              /* ny*nz */
        movq    %r10, S_NYZ(%rbp)
        movq    %r10, %r11
        imulq   %rdi, %r11              /* n = nx*ny*nz */
        movq    %r11, S_N(%rbp)

        movq    %rax, S_R(%rbp)         /* r  = work      */
        leaq    (%rax,%r11,8), %rcx
        movq    %rcx, S_P(%rbp)         /* p  = work + n  */
        leaq    (%rcx,%r11,8), %rcx
        movq    %rcx, S_AP(%rbp)        /* Ap = work + 2n */

/* ------------------------------------------------------------------
 * r = b - A*x      (computed into r), then p = r, rr = r^T r
 * ------------------------------------------------------------------ */
        movq    S_X(%rbp), %rsi         /* src vector = x   */
        movq    S_R(%rbp), %rdi         /* dst vector = r   */
        call_laplace_1:
        /* inline: r = A*x */
        movq    %rsi, %r8               /* u   */
        movq    %rdi, %r9               /* out */
        call    .Lapply_A

        /* r = b - r ; rr = r^T r ; p = r */
        movq    S_N(%rbp), %rcx
        movq    S_B(%rbp), %rsi
        movq    S_R(%rbp), %rdi
        movq    S_P(%rbp), %rdx
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %rax, %rax

        movq    %rcx, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Lsub1_tail
.Lsub1_loop:
        vmovupd (%rsi,%rax,8), %ymm1
        vmovupd (%rdi,%rax,8), %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1     /* b - Ax */
        vmovupd %ymm1, (%rdi,%rax,8)
        vmovupd %ymm1, (%rdx,%rax,8)
        vfmadd231pd %ymm1, %ymm1, %ymm3
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lsub1_loop
.Lsub1_tail:
        cmpq    %rcx, %rax
        jae     .Lsub1_done
.Lsub1_t1:
        vmovsd  (%rsi,%rax,8), %xmm1
        vsubsd  (%rdi,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        vmovsd  %xmm1, (%rdx,%rax,8)
        vfmadd231sd %xmm1, %xmm1, %xmm0
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lsub1_t1
.Lsub1_done:
        /* horizontal add of ymm3 into xmm0 */
        vextractf128 $1, %ymm3, %xmm1
        vaddpd  %xmm1, %xmm3, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, S_RR(%rbp)

/* ------------------------------------------------------------------
 * main loop
 * ------------------------------------------------------------------ */
        movq    S_ITERS(%rbp), %rbx
        testq   %rbx, %rbx
        jle     .Ldone

.Literloop:
        /* Ap = A*p */
        movq    S_P(%rbp),  %r8
        movq    S_AP(%rbp), %r9
        call    .Lapply_A

        /* pAp = p^T Ap */
        movq    S_N(%rbp), %rcx
        movq    S_P(%rbp), %rsi
        movq    S_AP(%rbp), %rdi
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %rax, %rax
        movq    %rcx, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Ldot_tail
.Ldot_loop:
        vmovupd (%rsi,%rax,8), %ymm1
        vmovupd (%rdi,%rax,8), %ymm2
        vfmadd231pd %ymm2, %ymm1, %ymm3
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Ldot_loop
.Ldot_tail:
        cmpq    %rcx, %rax
        jae     .Ldot_done
.Ldot_t1:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  (%rdi,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Ldot_t1
.Ldot_done:
        vextractf128 $1, %ymm3, %xmm1
        vaddpd  %xmm1, %xmm3, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = pAp */

        /* alpha = rr / pAp */
        vmovsd  S_RR(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, S_ALPHA(%rbp)

        /* x += alpha*p ; r -= alpha*Ap ; rr_new = r^T r */
        vbroadcastsd S_ALPHA(%rbp), %ymm7
        movq    S_N(%rbp), %rcx
        movq    S_X(%rbp), %rsi         /* x  */
        movq    S_P(%rbp), %rdi         /* p  */
        movq    S_R(%rbp), %rdx         /* r  */
        movq    S_AP(%rbp), %r11        /* Ap */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %ymm3, %ymm3, %ymm3
        xorq    %rax, %rax
        movq    %rcx, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Lupd_tail
.Lupd_loop:
        vmovupd (%rsi,%rax,8), %ymm1    /* x  */
        vmovupd (%rdi,%rax,8), %ymm2    /* p  */
        vfmadd231pd %ymm7, %ymm2, %ymm1 /* x + alpha*p */
        vmovupd %ymm1, (%rsi,%rax,8)
        vmovupd (%rdx,%rax,8), %ymm4    /* r  */
        vmovupd (%r11,%rax,8), %ymm5    /* Ap */
        vfnmadd231pd %ymm7, %ymm5, %ymm4 /* r - alpha*Ap */
        vmovupd %ymm4, (%rdx,%rax,8)
        vfmadd231pd %ymm4, %ymm4, %ymm3
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lupd_loop
.Lupd_tail:
        cmpq    %rcx, %rax
        jae     .Lupd_done
        vmovsd  S_ALPHA(%rbp), %xmm7
.Lupd_t1:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmovsd  (%rdi,%rax,8), %xmm2
        vfmadd231sd %xmm7, %xmm2, %xmm1
        vmovsd  %xmm1, (%rsi,%rax,8)
        vmovsd  (%rdx,%rax,8), %xmm4
        vmovsd  (%r11,%rax,8), %xmm5
        vfnmadd231sd %xmm7, %xmm5, %xmm4
        vmovsd  %xmm4, (%rdx,%rax,8)
        vfmadd231sd %xmm4, %xmm4, %xmm0
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lupd_t1
.Lupd_done:
        vextractf128 $1, %ymm3, %xmm1
        vaddpd  %xmm1, %xmm3, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0 = rr_new */

        /* beta = rr_new / rr ; rr = rr_new */
        vmovsd  S_RR(%rbp), %xmm2
        vmovsd  %xmm0, S_RR(%rbp)
        vdivsd  %xmm2, %xmm0, %xmm6     /* beta */

        /* p = r + beta*p */
        vbroadcastsd %xmm6, %ymm7
        movq    S_N(%rbp), %rcx
        movq    S_R(%rbp), %rdx
        movq    S_P(%rbp), %rdi
        xorq    %rax, %rax
        movq    %rcx, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Lpup_tail
.Lpup_loop:
        vmovupd (%rdi,%rax,8), %ymm1    /* p */
        vmovupd (%rdx,%rax,8), %ymm2    /* r */
        vfmadd132pd %ymm7, %ymm2, %ymm1 /* p*beta + r */
        vmovupd %ymm1, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lpup_loop
.Lpup_tail:
        cmpq    %rcx, %rax
        jae     .Lpup_done
.Lpup_t1:
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  %xmm6, %xmm1, %xmm1
        vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lpup_t1
.Lpup_done:

        decq    %rbx
        jne     .Literloop

.Ldone:
        vmovsd  S_RR(%rbp), %xmm0
        vzeroupper
        addq    $S_FRAME, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* ==================================================================
 * .Lapply_A:  out = A * u
 *   in:  %r8  = u pointer
 *        %r9  = out pointer
 *   grid dims read from stack slots via %rbp.
 *   clobbers: rax, rcx, rdx, rsi, rdi, r10, r11, r12, r13, r14, r15,
 *             xmm/ymm 0-8
 *   preserves: rbx, rbp, r8, r9
 *
 * (Au)_{ijk} = 6u_{ijk} - u_{i-1} - u_{i+1} - u_{j-1} - u_{j+1}
 *                       - u_{k-1} - u_{k+1}
 * ================================================================== */
.Lapply_A:
        movq    S_NX(%rbp), %r12        /* nx */
        movq    S_NY(%rbp), %r13        /* ny */
        movq    S_NZ(%rbp), %r14        /* nz */
        movq    S_NYZ(%rbp), %r15       /* ny*nz */

        xorq    %rsi, %rsi              /* i = 0 */
.LA_i:
        xorq    %rdi, %rdi              /* j = 0 */
.LA_j:
        /* base index of (i,j,0) = i*nyz + j*nz */
        movq    %rsi, %rax
        imulq   %r15, %rax
        movq    %rdi, %rcx
        imulq   %r14, %rcx
        addq    %rcx, %rax              /* rax = base */

        leaq    (%r8,%rax,8), %r10      /* u  + base  : row pointer */
        leaq    (%r9,%rax,8), %r11      /* out+ base  */

        /* ---- compute neighbour row pointers (or 0 if outside) ---- */
        /* i-1 */
        xorq    %rdx, %rdx
        testq   %rsi, %rsi
        je      1f
        movq    %r10, %rdx
        movq    %r15, %rax
        shlq    $3, %rax
        subq    %rax, %rdx              /* row - nyz */
1:      movq    %rdx, -112(%rbp)        /* pim */

        /* i+1 */
        xorq    %rdx, %rdx
        leaq    1(%rsi), %rax
        cmpq    %r12, %rax
        jae     2f
        movq    %r10, %rdx
        movq    %r15, %rax
        shlq    $3, %rax
        addq    %rax, %rdx
2:      movq    %rdx, -120(%rbp)        /* pip */

        /* j-1 */
        xorq    %rdx, %rdx
        testq   %rdi, %rdi
        je      3f
        movq    %r10, %rdx
        movq    %r14, %rax
        shlq    $3, %rax
        subq    %rax, %rdx
3:      movq    %rdx, -128(%rbp)        /* pjm */

        /* j+1 */
        xorq    %rdx, %rdx
        leaq    1(%rdi), %rax
        cmpq    %r13, %rax
        jae     4f
        movq    %r10, %rdx
        movq    %r14, %rax
        shlq    $3, %rax
        addq    %rax, %rdx
4:      movq    %rdx, -136(%rbp)        /* pjp */

        /* ---- scalar loop over k (robust for all nz) ---- */
        xorq    %rax, %rax              /* k = 0 */
.LA_k:
        /* 6*u[k] */
        vmovsd  (%r10,%rax,8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1     /* 2u */
        vaddsd  %xmm1, %xmm1, %xmm2     /* 4u */
        vaddsd  %xmm2, %xmm1, %xmm0     /* 6u */

        /* - u[i-1] */
        movq    -112(%rbp), %rdx
        testq   %rdx, %rdx
        je      5f
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
5:
        /* - u[i+1] */
        movq    -120(%rbp), %rdx
        testq   %rdx, %rdx
        je      6f
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
6:
        /* - u[j-1] */
        movq    -128(%rbp), %rdx
        testq   %rdx, %rdx
        je      7f
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
7:
        /* - u[j+1] */
        movq    -136(%rbp), %rdx
        testq   %rdx, %rdx
        je      8f
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
8:
        /* - u[k-1] */
        testq   %rax, %rax
        je      9f
        vsubsd  -8(%r10,%rax,8), %xmm0, %xmm0
9:
        /* - u[k+1] */
        leaq    1(%rax), %rcx
        cmpq    %r14, %rcx
        jae     10f
        vsubsd  8(%r10,%rax,8), %xmm0, %xmm0
10:
        vmovsd  %xmm0, (%r11,%rax,8)

        incq    %rax
        cmpq    %r14, %rax
        jb      .LA_k

        incq    %rdi
        cmpq    %r13, %rdi
        jb      .LA_j

        incq    %rsi
        cmpq    %r12, %rsi
        jb      .LA_i

        ret

        .size   cg,.-cg
        .section .note.GNU-stack,"",@progbits
