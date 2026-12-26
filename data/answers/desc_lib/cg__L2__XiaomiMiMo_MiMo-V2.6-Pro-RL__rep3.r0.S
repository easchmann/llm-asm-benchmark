/*
 * Assembly implementation of
 *
 *   double cg(long nx, long ny, long nz, long iters,
 *             const double *b, double *x, double *work);
 *
 * Conjugate gradient on the 7-point Laplacian (zero Dirichlet boundary)
 * on the nx x ny x nz grid, index (i,j,k) = (i*ny + j)*nz + k.
 *
 * work[0 .. n)      -> r
 * work[n .. 2n)     -> p
 * work[2n .. 3n)    -> q
 * with n = nx*ny*nz.
 *
 * All persistent state is kept in the stack frame since the internal
 * helper routines are allowed to clobber every scratch register.
 *
 *   -48(%rbp)  nx
 *   -56(%rbp)  ny
 *   -64(%rbp)  nz
 *   -72(%rbp)  b
 *   -80(%rbp)  x
 *   -88(%rbp)  r        (work)
 *   -96(%rbp)  p        (work + 8n)
 *  -104(%rbp)  q        (work + 16n)
 *  -112(%rbp)  remaining iterations
 *  -120(%rbp)  rr  = r^T r
 *  -128(%rbp)  8n   (byte length of one array)
 *  -136(%rbp)  8*nz        (line stride)
 *  -144(%rbp)  8*ny*nz     (plane stride)
 *  -152(%rbp)  scratch
 *  -160(%rbp)  p^T A p
 *  -168(%rbp)  rr_new
 */

        .text

/* =====================================================================
 *  cg : driver
 * ===================================================================== */
        .globl  cg
        .type   cg, @function
        .p2align 4
cg:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0xF8, %rsp                 /* keep 16-byte alignment */

        movq    %rdi, -48(%rbp)             /* nx */
        movq    %rsi, -56(%rbp)             /* ny */
        movq    %rdx, -64(%rbp)             /* nz */
        movq    %rcx, -112(%rbp)            /* iters */
        movq    %r8,  -72(%rbp)             /* b */
        movq    %r9,  -80(%rbp)             /* x */
        movq    16(%rbp), %rax              /* work */
        movq    %rax, -88(%rbp)             /* r = work */

        /* n = nx*ny*nz ; byte length of one array = 8n */
        movq    %rdi, %rax
        imulq   %rsi, %rax
        imulq   %rdx, %rax
        shlq    $3, %rax
        movq    %rax, -128(%rbp)

        movq    -88(%rbp), %rcx             /* r */
        leaq    (%rcx,%rax), %rdx           /* p = r + n */
        movq    %rdx, -96(%rbp)
        leaq    (%rdx,%rax), %rdx           /* q = p + n */
        movq    %rdx, -104(%rbp)

        /* strides */
        movq    -64(%rbp), %rdx             /* nz */
        shlq    $3, %rdx
        movq    %rdx, -136(%rbp)            /* 8*nz */
        imulq   -56(%rbp), %rdx             /* 8*ny*nz */
        movq    %rdx, -144(%rbp)

        /* initial residual:  r = A x   (resulting dot product unused) */
        movq    -80(%rbp), %rdi
        movq    -88(%rbp), %rsi
        call    .LapplyA

        /* r = b - r ; p = r ; returns r^T r */
        call    .Linit2
        vmovsd  %xmm0, -120(%rbp)

        movq    -112(%rbp), %rax
        testq   %rax, %rax
        jz      .Lcg_ret

.Lcg_iter:
        /* ---- q = A p ,  pAp = p^T q ------------------------------ */
        movq    -96(%rbp), %rdi
        movq    -104(%rbp), %rsi
        call    .LapplyA
        vmovsd  %xmm0, -160(%rbp)           /* pAp */

        /* alpha = rr / pAp */
        vmovsd  -120(%rbp), %xmm0
        vdivsd  -160(%rbp), %xmm0, %xmm0

        /* x += alpha p ; r -= alpha q ; rr_new = r^T r */
        movq    -80(%rbp), %rdi             /* x */
        movq    -96(%rbp), %rsi             /* p */
        movq    -88(%rbp), %rdx             /* r */
        movq    -104(%rbp), %rcx            /* q */
        call    .Lupdate
        vmovsd  %xmm0, -168(%rbp)           /* rr_new */

        /* beta = rr_new / rr */
        vdivsd  -120(%rbp), %xmm0, %xmm2
        vmovsd  %xmm0, -120(%rbp)           /* rr = rr_new */

        /* p = r + beta p */
        movq    -96(%rbp), %rdi             /* p */
        movq    -88(%rbp), %rsi             /* r */
        vmovsd  %xmm2, %xmm0
        call    .LupdateP

        decq    -112(%rbp)
        jnz     .Lcg_iter

.Lcg_ret:
        vmovsd  -120(%rbp), %xmm0
        addq    $0xF8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* =====================================================================
 * .LapplyA(u=rdi, y=rsi)
 *    y[p] = 6*u[p] - sum of the six neighbours of p
 *    returns sum_p u[p]*y[p] in xmm0
 *    May clobber every register except %rbp.
 * ===================================================================== */
        .p2align 4
.LapplyA:
        vmovapd .LC_six(%rip), %ymm5        /* 6.0 in 4 lanes */
        movq    -136(%rbp), %r14            /* 8*nz  */
        movq    -144(%rbp), %r15            /* 8*ny*nz */
        leaq    .LC_zero(%rip), %rbx        /* pointer to 0.0 */
        movq    %rdi, %r12                  /* u, line start */
        movq    %rsi, %r13                  /* y, line start */
        movq    -48(%rbp), %r10             /* i counter (nx .. 1) */
        vxorpd  %ymm7, %ymm7, %ymm7         /* vector part of u.y */
        vxorpd  %xmm9, %xmm9, %xmm9         /* scalar part of u.y */

.LapA_i:
        /* neighbour pointers along i (constant over the whole plane) */
        movq    %r12, %r8
        subq    %r15, %r8                   /* u[i-1,j,k] */
        cmpq    -48(%rbp), %r10
        cmove   %rbx, %r8                   /* first plane -> 0.0 */
        movq    %r12, %r9
        addq    %r15, %r9                   /* u[i+1,j,k] */
        cmpq    $1, %r10
        cmove   %rbx, %r9                   /* last plane -> 0.0 */

        movq    -56(%rbp), %r11             /* j counter (ny .. 1) */

.LapA_j:
        /* sum of the four "far" neighbours */
        vmovsd  (%r8), %xmm1
        vaddsd  (%r9), %xmm1, %xmm1
        movq    %r12, %rax
        subq    %r14, %rax                  /* u[i,j-1,k] */
        cmpq    -56(%rbp), %r11
        cmove   %rbx, %rax
        vaddsd  (%rax), %xmm1, %xmm1
        movq    %r12, %rax
        addq    %r14, %rax                  /* u[i,j+1,k] */
        cmpq    $1, %r11
        cmove   %rbx, %rax
        vaddsd  (%rax), %xmm1, %xmm1
        vmovsd  %xmm1, -152(%rbp)           /* s4 */
        vbroadcastsd -152(%rbp), %ymm4

        /* ---------- k = 0 ---------------------------------------- */
        movq    %r12, %rax
        addq    $8, %rax                    /* candidate &u[1] */
        cmpq    $16, %r14                   /* nz >= 2 ? */
        cmovb   %rbx, %rax                  /* else zero */
        vmovsd  (%r12), %xmm0               /* u[0] */
        vmovsd  (%rax), %xmm2               /* u[1] or 0 */
        vmulsd  %xmm5, %xmm0, %xmm6         /* 6*u[0] */
        vsubsd  %xmm2, %xmm6, %xmm6
        vsubsd  -152(%rbp), %xmm6, %xmm6    /* - s4 */
        vmovsd  %xmm6, (%r13)               /* y[0] */
        vmulsd  %xmm6, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm9, %xmm9

        /* ---------- k = nz-1 ------------------------------------- */
        cmpq    $16, %r14
        jb      .LapA_nolast
        movq    %r12, %rax
        addq    %r14, %rax                  /* &u[nz] */
        vmovsd  -8(%rax), %xmm0             /* u[nz-1] */
        vmovsd  -16(%rax), %xmm1            /* u[nz-2] */
        vmulsd  %xmm5, %xmm0, %xmm6
        vsubsd  %xmm1, %xmm6, %xmm6
        vsubsd  -152(%rbp), %xmm6, %xmm6
        vmovsd  %xmm6, -8(%r13,%r14)        /* y[nz-1] */
        vmulsd  %xmm6, %xmm0, %xmm2
        vaddsd  %xmm2, %xmm9, %xmm9
.LapA_nolast:

        /* ---------- interior k = 1 .. nz-2 ----------------------- */
        xorl    %edx, %edx                  /* byte length of interior */
        cmpq    $24, %r14                   /* nz >= 3 ? */
        jb      .LapA_noint
        movq    %r14, %rdx
        subq    $16, %rdx                   /* (nz-2)*8 */
.LapA_noint:
        leaq    8(%r12), %rdi               /* &u[1] */
        leaq    8(%r13), %rsi               /* &y[1] */
        movq    %rdx, %rcx
        andq    $-32, %rcx                  /* full vector part */
        xorl    %eax, %eax                  /* byte offset */
        testq   %rcx, %rcx
        jz      .LapA_tail

        .p2align 4
.LapA_vec:
        vmovupd (%rdi,%rax), %ymm0          /* centre */
        vmovupd -8(%rdi,%rax), %ymm1        /* k-1 */
        vmovupd  8(%rdi,%rax), %ymm2        /* k+1 */
        vaddpd  %ymm2, %ymm1, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm3         /* + s4 */
        vmulpd  %ymm5, %ymm0, %ymm6         /* 6*centre */
        vsubpd  %ymm3, %ymm6, %ymm6
        vmovupd %ymm6, (%rsi,%rax)          /* store */
        vmulpd  %ymm6, %ymm0, %ymm3
        vaddpd  %ymm3, %ymm7, %ymm7
        addq    $32, %rax
        cmpq    %rcx, %rax
        jb      .LapA_vec

.LapA_tail:
        cmpq    %rdx, %rax
        jae     .LapA_lineend
        .p2align 4
.LapA_scal:
        vmovsd  (%rdi,%rax), %xmm0
        vmovsd  -8(%rdi,%rax), %xmm1
        vmovsd  8(%rdi,%rax), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm3
        vaddsd  -152(%rbp), %xmm3, %xmm3    /* + s4 */
        vmulsd  %xmm5, %xmm0, %xmm6
        vsubsd  %xmm3, %xmm6, %xmm6
        vmovsd  %xmm6, (%rsi,%rax)
        vmulsd  %xmm6, %xmm0, %xmm3
        vaddsd  %xmm3, %xmm9, %xmm9
        addq    $8, %rax
        cmpq    %rdx, %rax
        jb      .LapA_scal

.LapA_lineend:
        addq    %r14, %r12                  /* next line */
        addq    %r14, %r13
        decq    %r11
        jnz     .LapA_j
        decq    %r10
        jnz     .LapA_i

        /* horizontal reduction of the dot product */
        vextractf128 $1, %ymm7, %xmm8
        vaddpd  %xmm8, %xmm7, %xmm8
        vunpckhpd %xmm8, %xmm8, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0
        vaddsd  %xmm9, %xmm0, %xmm0
        ret

/* =====================================================================
 * .Linit2
 *    r = b - r ;  p = r ;  returns r^T r in xmm0
 *    (r currently holds A x, computed by .LapplyA)
 * ===================================================================== */
        .p2align 4
.Linit2:
        movq    -72(%rbp), %r8              /* b */
        movq    -88(%rbp), %r9              /* r */
        movq    -96(%rbp), %r10             /* p */
        movq    -128(%rbp), %r11            /* 8n */
        movq    %r11, %rcx
        andq    $-32, %rcx                  /* vector part */
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %xmm7, %xmm7, %xmm7
        xorl    %eax, %eax
        testq   %rcx, %rcx
        jz      .Li2_tail
        .p2align 4
.Li2_vec:
        vmovupd (%r8,%rax), %ymm1           /* b */
        vmovupd (%r9,%rax), %ymm2           /* A x */
        vsubpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%r9,%rax)           /* r */
        vmovupd %ymm1, (%r10,%rax)          /* p */
        vmulpd  %ymm1, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        addq    $32, %rax
        cmpq    %rcx, %rax
        jb      .Li2_vec
.Li2_tail:
        cmpq    %r11, %rax
        jae     .Li2_done
.Li2_scal:
        vmovsd  (%r8,%rax), %xmm1
        vsubsd  (%r9,%rax), %xmm1, %xmm1
        vmovsd  %xmm1, (%r9,%rax)
        vmovsd  %xmm1, (%r10,%rax)
        vmulsd  %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm7, %xmm7
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      .Li2_scal
.Li2_done:
        vextractf128 $1, %ymm6, %xmm0
        vaddpd  %xmm0, %xmm6, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm0
        vaddsd  %xmm7, %xmm0, %xmm0
        ret

/* =====================================================================
 * .Lupdate(x=rdi, p=rsi, r=rdx, q=rcx, alpha=xmm0)
 *    x += alpha*p ;  r -= alpha*q ;  returns r^T r in xmm0
 * ===================================================================== */
        .p2align 4
.Lupdate:
        vmovsd  %xmm0, -152(%rbp)
        vbroadcastsd -152(%rbp), %ymm8
        movq    -128(%rbp), %r8
        movq    %r8, %r9
        andq    $-32, %r9
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %xmm7, %xmm7, %xmm7
        xorl    %eax, %eax
        testq   %r9, %r9
        jz      .Lu_tail
        .p2align 4
.Lu_vec:
        vmovupd (%rdi,%rax), %ymm0          /* x */
        vmovupd (%rsi,%rax), %ymm1          /* p */
        vmulpd  %ymm8, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax)
        vmovupd (%rdx,%rax), %ymm2          /* r */
        vmovupd (%rcx,%rax), %ymm3          /* q */
        vmulpd  %ymm8, %ymm3, %ymm3
        vsubpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx,%rax)
        vmulpd  %ymm2, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm6, %ymm6
        addq    $32, %rax
        cmpq    %r9, %rax
        jb      .Lu_vec
.Lu_tail:
        cmpq    %r8, %rax
        jae     .Lu_done
.Lu_scal:
        vmovsd  (%rdi,%rax), %xmm0
        vmovsd  (%rsi,%rax), %xmm1
        vmulsd  -152(%rbp), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax)
        vmovsd  (%rdx,%rax), %xmm2
        vmovsd  (%rcx,%rax), %xmm3
        vmulsd  -152(%rbp), %xmm3, %xmm3
        vsubsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%rax)
        vmulsd  %xmm2, %xmm2, %xmm3
        vaddsd  %xmm3, %xmm7, %xmm7
        addq    $8, %rax
        cmpq    %r8, %rax
        jb      .Lu_scal
.Lu_done:
        vextractf128 $1, %ymm6, %xmm0
        vaddpd  %xmm0, %xmm6, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm0
        vaddsd  %xmm7, %xmm0, %xmm0
        ret

/* =====================================================================
 * .LupdateP(p=rdi, r=rsi, beta=xmm0)
 *    p = r + beta*p
 * ===================================================================== */
        .p2align 4
.LupdateP:
        vmovsd  %xmm0, -152(%rbp)
        vbroadcastsd -152(%rbp), %ymm8
        movq    -128(%rbp), %r8
        movq    %r8, %r9
        andq    $-32, %r9
        xorl    %eax, %eax
        testq   %r9, %r9
        jz      .Lp_tail
        .p2align 4
.Lp_vec:
        vmovupd (%rdi,%rax), %ymm0          /* p */
        vmovupd (%rsi,%rax), %ymm1          /* r */
        vmulpd  %ymm8, %ymm0, %ymm0
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax)
        addq    $32, %rax
        cmpq    %r9, %rax
        jb      .Lp_vec
.Lp_tail:
        cmpq    %r8, %rax
        jae     .Lp_done
.Lp_scal:
        vmovsd  (%rdi,%rax), %xmm0
        vmovsd  (%rsi,%rax), %xmm1
        vmulsd  -152(%rbp), %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax)
        addq    $8, %rax
        cmpq    %r8, %rax
        jb      .Lp_scal
.Lp_done:
        ret

/* =====================================================================
 *  constants
 * ===================================================================== */
        .section .rodata
        .align 32
.LC_six:
        .double 6.0
        .double 6.0
        .double 6.0
        .double 6.0
.LC_zero:
        .double 0.0

        .section .note.GNU-stack,"",@progbits
