/* cg.S -- unpreconditioned conjugate gradient, 3D 7-point Laplacian
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * SysV AMD64: rdi=nx rsi=ny rdx=nz rcx=iters r8=b r9=x, work on stack
 *
 * work layout: r = work, p = work+n, q = work+2n   (n = nx*ny*nz)
 */

        .text
        .globl  cg
        .type   cg, @function

/* ----- frame slots (relative to %rbp, all below the saved regs) ----- */
        .set    S_NX,    -8
        .set    S_NY,    -16
        .set    S_NZ,    -24
        .set    S_IT,    -32
        .set    S_B,     -40
        .set    S_X,     -48
        .set    S_R,     -56
        .set    S_P,     -64
        .set    S_Q,     -72
        .set    S_N,     -80
        .set    S_NYNZ,  -88
        .set    S_RR,    -96
        .set    S_TMP,   -104
        .set    S_IM,    -112
        .set    S_IP,    -120
        .set    S_JM,    -128
        .set    S_JP,    -136

cg:
        /* Save callee-saved registers FIRST, then build the frame so the
           local slots at negative %rbp offsets cannot overlap them.      */
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rbp
        movq    %rsp, %rbp
        subq    $176, %rsp

        /* incoming stack at entry: [ret][work] -> after 6 pushes,
           work is at %rbp + 8(ret) + 8*6(pushes)... compute directly:
           %rbp points at saved rbp; saved regs above: r15,r14,r13,r12,rbx
           then return address, then work.
           => work at 8*(1+5+1) = 56(%rbp)                               */

        movq    %rdi, S_NX(%rbp)
        movq    %rsi, S_NY(%rbp)
        movq    %rdx, S_NZ(%rbp)
        movq    %rcx, S_IT(%rbp)
        movq    %r8,  S_B(%rbp)
        movq    %r9,  S_X(%rbp)

        movq    56(%rbp), %rax          /* work */

        movq    %rsi, %rcx
        imulq   %rdx, %rcx              /* ny*nz */
        movq    %rcx, S_NYNZ(%rbp)
        movq    %rdi, %rdx
        imulq   %rcx, %rdx              /* n = nx*ny*nz */
        movq    %rdx, S_N(%rbp)

        movq    %rax, S_R(%rbp)
        leaq    (%rax,%rdx,8), %rcx
        movq    %rcx, S_P(%rbp)
        leaq    (%rcx,%rdx,8), %rcx
        movq    %rcx, S_Q(%rbp)

/* ================= r = b - A x ; p = r ; rr = r.r ================= */
        movq    S_X(%rbp), %rdi
        movq    S_Q(%rbp), %rsi
        call    .Lspmv                  /* q = A x */

        movq    S_B(%rbp), %rdi
        movq    S_Q(%rbp), %rsi
        movq    S_R(%rbp), %rdx
        movq    S_P(%rbp), %rbx
        movq    S_N(%rbp), %rcx
        xorq    %rax, %rax
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rcx, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Lr0_tail
.Lr0_vec:
        vmovupd (%rdi,%rax,8), %ymm1
        vsubpd  (%rsi,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%rdx,%rax,8)
        vmovupd %ymm1, (%rbx,%rax,8)
        vmulpd  %ymm1, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm3, %ymm3
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lr0_vec
.Lr0_tail:
        cmpq    %rcx, %rax
        jae     .Lr0_red
.Lr0_sc:
        vmovsd  (%rdi,%rax,8), %xmm1
        vsubsd  (%rsi,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rdx,%rax,8)
        vmovsd  %xmm1, (%rbx,%rax,8)
        vmulsd  %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm3, %xmm3
        addq    $1, %rax
        cmpq    %rcx, %rax
        jb      .Lr0_sc
.Lr0_red:
        vextractf128 $1, %ymm3, %xmm0
        vaddpd  %xmm0, %xmm3, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, S_RR(%rbp)

/* ===================== iteration loop ===================== */
        movq    S_IT(%rbp), %r15        /* remaining iterations */
        testq   %r15, %r15
        jle     .Ldone

.Literate:
        /* q = A p */
        movq    S_P(%rbp), %rdi
        movq    S_Q(%rbp), %rsi
        call    .Lspmv

        /* pq = p . q */
        movq    S_P(%rbp), %rdi
        movq    S_Q(%rbp), %rsi
        movq    S_N(%rbp), %rcx
        xorq    %rax, %rax
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rcx, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Lpq_tail
.Lpq_vec:
        vmovupd (%rdi,%rax,8), %ymm1
        vmulpd  (%rsi,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lpq_vec
.Lpq_tail:
        cmpq    %rcx, %rax
        jae     .Lpq_red
.Lpq_sc:
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  (%rsi,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        addq    $1, %rax
        cmpq    %rcx, %rax
        jb      .Lpq_sc
.Lpq_red:
        vextractf128 $1, %ymm3, %xmm0
        vaddpd  %xmm0, %xmm3, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0    /* xmm0 = p.q */

        /* alpha = rr / (p.q) */
        vmovsd  S_RR(%rbp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vbroadcastsd %xmm1, %ymm4       /* ymm4 = alpha (4x) */
        vmovsd  %xmm1, S_TMP(%rbp)

        /* x += alpha*p ; r -= alpha*q ; rr_new = r.r */
        movq    S_X(%rbp), %rdi
        movq    S_P(%rbp), %rsi
        movq    S_R(%rbp), %rdx
        movq    S_Q(%rbp), %rbx
        movq    S_N(%rbp), %rcx
        xorq    %rax, %rax
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rcx, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Lupd_tail
.Lupd_vec:
        vmovupd (%rsi,%rax,8), %ymm0    /* p */
        vmulpd  %ymm4, %ymm0, %ymm0     /* alpha*p */
        vaddpd  (%rdi,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax,8)    /* x */

        vmovupd (%rbx,%rax,8), %ymm1    /* q */
        vmulpd  %ymm4, %ymm1, %ymm1     /* alpha*q */
        vmovupd (%rdx,%rax,8), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx,%rax,8)    /* r */
        vmulpd  %ymm2, %ymm2, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lupd_vec
.Lupd_tail:
        cmpq    %rcx, %rax
        jae     .Lupd_red
        vmovsd  S_TMP(%rbp), %xmm4
.Lupd_sc:
        vmovsd  (%rsi,%rax,8), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)

        vmovsd  (%rbx,%rax,8), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1
        vmovsd  (%rdx,%rax,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%rax,8)
        vmulsd  %xmm2, %xmm2, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3
        addq    $1, %rax
        cmpq    %rcx, %rax
        jb      .Lupd_sc
.Lupd_red:
        vextractf128 $1, %ymm3, %xmm0
        vaddpd  %xmm0, %xmm3, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* new rr */

        /* beta = rr_new / rr_old ; rr = rr_new */
        vmovsd  S_RR(%rbp), %xmm1
        vmovsd  %xmm0, S_RR(%rbp)
        vdivsd  %xmm1, %xmm0, %xmm2     /* beta */

        /* last iteration? p update not needed */
        decq    %r15
        jz      .Ldone

        vbroadcastsd %xmm2, %ymm4
        vmovsd  %xmm2, S_TMP(%rbp)

        /* p = r + beta*p */
        movq    S_R(%rbp), %rdi
        movq    S_P(%rbp), %rsi
        movq    S_N(%rbp), %rcx
        xorq    %rax, %rax
        movq    %rcx, %r10
        andq    $-4, %r10
        testq   %r10, %r10
        je      .Lp_tail
.Lp_vec:
        vmovupd (%rsi,%rax,8), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  (%rdi,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rsi,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lp_vec
.Lp_tail:
        cmpq    %rcx, %rax
        jae     .Lp_next
        vmovsd  S_TMP(%rbp), %xmm4
.Lp_sc:
        vmovsd  (%rsi,%rax,8), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi,%rax,8)
        addq    $1, %rax
        cmpq    %rcx, %rax
        jb      .Lp_sc
.Lp_next:
        jmp     .Literate

.Ldone:
        vmovsd  S_RR(%rbp), %xmm0
        vzeroupper
        movq    %rbp, %rsp
        popq    %rbp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

/* ================================================================== */
/*  .Lspmv :  out = A * u                                             */
/*     in:  %rdi = u, %rsi = out                                      */
/*     preserves: r15, rdi, rsi, rbp                                  */
/*                                                                    */
/*  out[(i*ny+j)*nz+k] = 6*u - u(i-1) - u(i+1)                        */
/*                         - u(j-1) - u(j+1) - u(k-1) - u(k+1)        */
/*  with out-of-grid neighbours treated as 0.                         */
/* ================================================================== */
.Lspmv:
        pushq   %rdi
        pushq   %rsi
        pushq   %r15

        movq    S_NX(%rbp), %r8         /* nx */
        movq    S_NY(%rbp), %r9         /* ny */
        movq    S_NZ(%rbp), %r10        /* nz */
        movq    S_NYNZ(%rbp), %r11      /* ny*nz */

        vmovsd  .Lsix(%rip), %xmm15
        vbroadcastsd .Lsix(%rip), %ymm14

        xorq    %r12, %r12              /* i = 0 */
.Lsp_i:
        xorq    %r13, %r13              /* j = 0 */
.Lsp_j:
        /* base = (i*ny + j)*nz */
        movq    %r12, %rax
        imulq   %r9, %rax
        addq    %r13, %rax
        imulq   %r10, %rax              /* base index */

        leaq    (%rdi,%rax,8), %rbx     /* uc  = &u[base]   */
        leaq    (%rsi,%rax,8), %rdx     /* oc  = &out[base] */

        /* ---- i-neighbour row pointers (0 if out of range) ---- */
        testq   %r12, %r12
        je      .Lsp_no_im
        movq    %rbx, %r14
        movq    %r11, %rax
        shlq    $3, %rax
        subq    %rax, %r14              /* uim = uc - ny*nz */
        jmp     .Lsp_have_im
.Lsp_no_im:
        xorq    %r14, %r14
.Lsp_have_im:
        movq    %r14, S_IM(%rbp)

        leaq    1(%r12), %rcx
        cmpq    %r8, %rcx
        jae     .Lsp_no_ip
        movq    %rbx, %r14
        movq    %r11, %rax
        shlq    $3, %rax
        addq    %rax, %r14              /* uip = uc + ny*nz */
        jmp     .Lsp_have_ip
.Lsp_no_ip:
        xorq    %r14, %r14
.Lsp_have_ip:
        movq    %r14, S_IP(%rbp)

        /* ---- j-neighbour row pointers ---- */
        testq   %r13, %r13
        je      .Lsp_no_jm
        movq    %rbx, %r14
        movq    %r10, %rax
        shlq    $3, %rax
        subq    %rax, %r14              /* ujm = uc - nz */
        jmp     .Lsp_have_jm
.Lsp_no_jm:
        xorq    %r14, %r14
.Lsp_have_jm:
        movq    %r14, S_JM(%rbp)

        leaq    1(%r13), %rcx
        cmpq    %r9, %rcx
        jae     .Lsp_no_jp
        movq    %rbx, %r14
        movq    %r10, %rax
        shlq    $3, %rax
        addq    %rax, %r14              /* ujp = uc + nz */
        jmp     .Lsp_have_jp
.Lsp_no_jp:
        xorq    %r14, %r14
.Lsp_have_jp:
        movq    %r14, S_JP(%rbp)

/* ------------- inner loop over k ------------- */
/* acc = 6*uc[k] - uim[k] - uip[k] - ujm[k] - ujp[k]
 *       - (k>0    ? uc[k-1] : 0)
 *       - (k<nz-1 ? uc[k+1] : 0)
 *
 * Vector part covers k in [1, nz-1) in chunks of 4, so that the
 * k-1 / k+1 loads stay inside the row.  k=0 and the tail are scalar.
 */
        movq    %r10, %rcx
        subq    $2, %rcx
        jle     .Lsp_k_scalar_all       /* nz <= 2: all scalar */

        xorq    %rax, %rax              /* k = 0 */
        call    .Lsp_point              /* k = 0 scalar, rax -> 1 */

        /* vector over k = 1 .. nz-2 */
        movq    %r10, %rcx
        subq    $1, %rcx                /* nz-1 (exclusive limit) */
        subq    %rax, %rcx              /* count = nz-2 */
        andq    $-4, %rcx
        addq    %rax, %rcx              /* vend = 1 + 4*floor((nz-2)/4) */

        cmpq    %rcx, %rax
        jae     .Lsp_k_scalar_tail
.Lsp_kvec:
        vmovupd (%rbx,%rax,8), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0    /* 6*uc */

        vmovupd -8(%rbx,%rax,8), %ymm1  /* uc[k-1] */
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%rbx,%rax,8), %ymm1   /* uc[k+1] */
        vsubpd  %ymm1, %ymm0, %ymm0

        movq    S_IM(%rbp), %r14
        testq   %r14, %r14
        je      .Lsp_v1
        vmovupd (%r14,%rax,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
.Lsp_v1:
        movq    S_IP(%rbp), %r14
        testq   %r14, %r14
        je      .Lsp_v2
        vmovupd (%r14,%rax,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
.Lsp_v2:
        movq    S_JM(%rbp), %r14
        testq   %r14, %r14
        je      .Lsp_v3
        vmovupd (%r14,%rax,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
.Lsp_v3:
        movq    S_JP(%rbp), %r14
        testq   %r14, %r14
        je      .Lsp_v4
        vmovupd (%r14,%rax,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
.Lsp_v4:
        vmovupd %ymm0, (%rdx,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lsp_kvec
        jmp     .Lsp_k_scalar_tail

.Lsp_k_scalar_all:
        xorq    %rax, %rax
.Lsp_k_scalar_tail:
        cmpq    %r10, %rax
        jae     .Lsp_k_end
.Lsp_sc_loop:
        call    .Lsp_point
        cmpq    %r10, %rax
        jb      .Lsp_sc_loop
.Lsp_k_end:

        incq    %r13
        cmpq    %r9, %r13
        jb      .Lsp_j

        incq    %r12
        cmpq    %r8, %r12
        jb      .Lsp_i

        popq    %r15
        popq    %rsi
        popq    %rdi
        ret

/* ---- scalar single point helper ----
 * in : %rax = k, %rbx = uc, %rdx = oc, %r10 = nz,
 *      row pointers in S_IM/S_IP/S_JM/S_JP(%rbp)
 * out: out[k] written, %rax incremented by 1
 * clobbers: %r14, xmm0, xmm1
 */
.Lsp_point:
        vmovsd  (%rbx,%rax,8), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0

        testq   %rax, %rax
        je      .Lsp_p_km
        vmovsd  -8(%rbx,%rax,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Lsp_p_km:
        leaq    1(%rax), %r14
        cmpq    %r10, %r14
        jae     .Lsp_p_kp
        vmovsd  8(%rbx,%rax,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Lsp_p_kp:
        movq    S_IM(%rbp), %r14
        testq   %r14, %r14
        je      .Lsp_p_1
        vmovsd  (%r14,%rax,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Lsp_p_1:
        movq    S_IP(%rbp), %r14
        testq   %r14, %r14
        je      .Lsp_p_2
        vmovsd  (%r14,%rax,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Lsp_p_2:
        movq    S_JM(%rbp), %r14
        testq   %r14, %r14
        je      .Lsp_p_3
        vmovsd  (%r14,%rax,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Lsp_p_3:
        movq    S_JP(%rbp), %r14
        testq   %r14, %r14
        je      .Lsp_p_4
        vmovsd  (%r14,%rax,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
.Lsp_p_4:
        vmovsd  %xmm0, (%rdx,%rax,8)
        incq    %rax
        ret

        .size   cg, .-cg

        .section .rodata
        .align  8
.Lsix:
        .double 6.0

        .section .note.GNU-stack,"",@progbits
