/* Conjugate gradient for the 7-point Laplacian on an nx x ny x nz grid.
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work);
 *
 * Arguments on entry:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x,
 *   8(%rsp) = work
 *
 * work layout (n = nx*ny*nz doubles each):
 *   r  = work
 *   p  = work + n
 *   Ap = work + 2n
 */

        .text
        .globl  cg
        .type   cg,@function

/* ---- stack slots relative to %rbp ---- */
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
        .set    S_PIM,  -112
        .set    S_PIP,  -120
        .set    S_PJM,  -128
        .set    S_PJP,  -136
        .set    S_RET,  -144         /* return label for apply_A */
        .set    S_U,    -152         /* u   pointer for apply_A */
        .set    S_OUT,  -160         /* out pointer for apply_A */
        .set    S_FRAME,256

cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $S_FRAME, %rsp

        /* 7th argument (work) is at 16(%rbp) with this standard frame:
         *   0(%rbp)  = saved rbp
         *   8(%rbp)  = return address
         *   16(%rbp) = work                                            */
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
 * r = b - A*x, p = r, rr = r^T r
 * ------------------------------------------------------------------ */
        movq    S_X(%rbp), %rax
        movq    %rax, S_U(%rbp)         /* u   = x */
        movq    S_R(%rbp), %rax
        movq    %rax, S_OUT(%rbp)       /* out = r */
        leaq    .LA_ret0(%rip), %rax
        movq    %rax, S_RET(%rbp)
        jmp     .Lapply_A
.LA_ret0:

        /* r = b - r ; rr = r^T r ; p = r */
        movq    S_N(%rbp), %rcx
        movq    S_B(%rbp), %rsi
        movq    S_R(%rbp), %rdi
        movq    S_P(%rbp), %rdx
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm3, %xmm3, %xmm3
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
        movq    S_P(%rbp), %rax
        movq    %rax, S_U(%rbp)
        movq    S_AP(%rbp), %rax
        movq    %rax, S_OUT(%rbp)
        leaq    .LA_ret1(%rip), %rax
        movq    %rax, S_RET(%rbp)
        jmp     .Lapply_A
.LA_ret1:

        /* pAp = p^T Ap */
        movq    S_N(%rbp), %rcx
        movq    S_P(%rbp), %rsi
        movq    S_AP(%rbp), %rdi
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm3, %xmm3, %xmm3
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
        vxorpd  %xmm3, %xmm3, %xmm3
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
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* ==================================================================
 * .Lapply_A:  out = A * u
 *   in:  S_U(%rbp)   = u pointer
 *        S_OUT(%rbp) = out pointer
 *        S_RET(%rbp) = address to jump back to
 *   grid dims read from stack slots via %rbp.
 *   clobbers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11,
 *             r12, r13, r14, r15, xmm0-xmm2
 *   preserves: rbx, rbp
 *
 * (Au)_{ijk} = 6u_{ijk} - u_{i-1} - u_{i+1} - u_{j-1} - u_{j+1}
 *                       - u_{k-1} - u_{k+1}
 * ================================================================== */
.Lapply_A:
        movq    S_NX(%rbp),  %r12       /* nx    */
        movq    S_NY(%rbp),  %r13       /* ny    */
        movq    S_NZ(%rbp),  %r14       /* nz    */
        movq    S_NYZ(%rbp), %r15       /* ny*nz */
        movq    S_U(%rbp),   %r8        /* u     */
        movq    S_OUT(%rbp), %r9        /* out   */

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

        leaq    (%r8,%rax,8), %r10      /* u   + base : row pointer */
        leaq    (%r9,%rax,8), %r11      /* out + base */

        /* ---- neighbour row pointers (0 means "outside the grid") ---- */
        /* i-1 */
        xorq    %rdx, %rdx
        testq   %rsi, %rsi
        je      1f
        movq    %r15, %rax
        shlq    $3, %rax
        movq    %r10, %rdx
        subq    %rax, %rdx              /* row - nyz */
1:      movq    %rdx, S_PIM(%rbp)

        /* i+1 */
        xorq    %rdx, %rdx
        leaq    1(%rsi), %rax
        cmpq    %r12, %rax
        jae     2f
        movq    %r15, %rax
        shlq    $3, %rax
        movq    %r10, %rdx
        addq    %rax, %rdx
2:      movq    %rdx, S_PIP(%rbp)

        /* j-1 */
        xorq    %rdx, %rdx
        testq   %rdi, %rdi
        je      3f
        movq    %r14, %rax
        shlq    $3, %rax
        movq    %r10, %rdx
        subq    %rax, %rdx
3:      movq    %rdx, S_PJM(%rbp)

        /* j+1 */
        xorq    %rdx, %rdx
        leaq    1(%rdi), %rax
        cmpq    %r13, %rax
        jae     4f
        movq    %r14, %rax
        shlq    $3, %rax
        movq    %r10, %rdx
        addq    %rax, %rdx
4:      movq    %rdx, S_PJP(%rbp)

        /* ---- scalar loop over k (robust for all nz) ---- */
        xorq    %rax, %rax              /* k = 0 */
.LA_k:
        /* 6*u[k] */
        vmovsd  (%r10,%rax,8), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1     /* 2u */
        vaddsd  %xmm1, %xmm1, %xmm2     /* 4u */
        vaddsd  %xmm2, %xmm1, %xmm0     /* 6u */

        /* - u[i-1,j,k] */
        movq    S_PIM(%rbp), %rdx
        testq   %rdx, %rdx
        je      5f
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
5:
        /* - u[i+1,j,k] */
        movq    S_PIP(%rbp), %rdx
        testq   %rdx, %rdx
        je      6f
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
6:
        /* - u[i,j-1,k] */
        movq    S_PJM(%rbp), %rdx
        testq   %rdx, %rdx
        je      7f
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
7:
        /* - u[i,j+1,k] */
        movq    S_PJP(%rbp), %rdx
        testq   %rdx, %rdx
        je      8f
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
8:
        /* - u[i,j,k-1] */
        testq   %rax, %rax
        je      9f
        vsubsd  -8(%r10,%rax,8), %xmm0, %xmm0
9:
        /* - u[i,j,k+1] */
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

        jmp     *S_RET(%rbp)

        .size   cg,.-cg
        .section .note.GNU-stack,"",@progbits
