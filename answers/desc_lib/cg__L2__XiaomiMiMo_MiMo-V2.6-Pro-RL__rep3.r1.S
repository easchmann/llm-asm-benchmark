/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work);
 *
 * Conjugate gradient for A x = b with
 *   (A u)_{ijk} = 6 u_{ijk} - u_{i-1,j,k} - u_{i+1,j,k}
 *                          - u_{i,j-1,k} - u_{i,j+1,k}
 *                          - u_{i,j,k-1} - u_{i,j,k+1},  u = 0 outside.
 *
 * Grid point (i,j,k) lives at index (i*ny + j)*nz + k, hence
 *   k : stride 8 bytes,  j : stride 8*nz,  i : stride 8*ny*nz.
 *
 * work usage (n = nx*ny*nz elements):
 *   work[0 .. n)      -> r
 *   work[n .. 2n)     -> p
 *   work[2n .. 3n)    -> q
 *
 * Return value: r_iters^T r_iters,  x holds x_iters.
 *
 * Everything that has to survive across the internal helpers is kept in
 * the stack frame (the helpers may clobber all scratch registers).
 *
 *   -48(%rbp)  nx
 *   -56(%rbp)  ny
 *   -64(%rbp)  nz
 *   -72(%rbp)  b
 *   -80(%rbp)  x
 *   -88(%rbp)  r
 *   -96(%rbp)  p
 *  -104(%rbp)  q
 *  -112(%rbp)  iterations left
 *  -120(%rbp)  rr = r^T r
 *  -128(%rbp)  8n           (byte length of one array)
 *  -136(%rbp)  8*nz         (line stride)
 *  -144(%rbp)  8*ny*nz      (plane stride)
 *  -152(%rbp)  scratch (mask build)
 *  -160(%rbp)  p^T A p
 */

        .text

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
        subq    $0xF8, %rsp                 /* 16 byte aligned */

        movq    %rdi, -48(%rbp)             /* nx */
        movq    %rsi, -56(%rbp)             /* ny */
        movq    %rdx, -64(%rbp)             /* nz */
        movq    %rcx, -112(%rbp)            /* iters */
        movq    %r8,  -72(%rbp)             /* b */
        movq    %r9,  -80(%rbp)             /* x */
        movq    16(%rbp), %rax              /* work */
        movq    %rax, -88(%rbp)             /* r = work */

        /* 8n : byte length of one array */
        movq    %rdi, %rax
        imulq   %rsi, %rax
        imulq   %rdx, %rax
        shlq    $3, %rax
        movq    %rax, -128(%rbp)

        movq    -88(%rbp), %rcx
        leaq    (%rcx,%rax), %rdx           /* p = r + 8n */
        movq    %rdx, -96(%rbp)
        leaq    (%rdx,%rax), %rdx           /* q = p + 8n */
        movq    %rdx, -104(%rbp)

        /* strides */
        movq    -64(%rbp), %rdx             /* nz */
        shlq    $3, %rdx
        movq    %rdx, -136(%rbp)            /* 8*nz */
        imulq   -56(%rbp), %rdx             /* 8*ny*nz */
        movq    %rdx, -144(%rbp)

        /* r = A x   (dot product not needed here) */
        movq    -80(%rbp), %rdi
        movq    -88(%rbp), %rsi
        call    .LapplyA

        /* r = b - r ; p = r ; rr = r^T r */
        call    .Linit2
        vmovsd  %xmm0, -120(%rbp)

        movq    -112(%rbp), %rax
        testq   %rax, %rax
        jz      .Lcg_ret

        .p2align 4
.Lcg_iter:
        /* q = A p ; pAp = p^T q */
        movq    -96(%rbp), %rdi
        movq    -104(%rbp), %rsi
        call    .LapplyA
        vmovsd  %xmm0, -160(%rbp)           /* pAp */

        /* alpha = rr / pAp */
        vmovsd  -120(%rbp), %xmm0
        vdivsd  -160(%rbp), %xmm0, %xmm0

        /* x += alpha p ; r -= alpha q ; new rr in xmm0 */
        movq    -80(%rbp), %rdi             /* x */
        movq    -96(%rbp), %rsi             /* p */
        movq    -88(%rbp), %rdx             /* r */
        movq    -104(%rbp), %rcx            /* q */
        call    .Lupdate

        /* beta = rr_new / rr_old */
        vdivsd  -120(%rbp), %xmm0, %xmm1
        vmovsd  %xmm0, -120(%rbp)           /* rr = rr_new */
        vmovapd %xmm1, %xmm0                /* beta */

        /* p = r + beta p */
        movq    -96(%rbp), %rdi             /* p */
        movq    -88(%rbp), %rsi             /* r */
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
        .size   cg, .-cg

/* =====================================================================
 * .LapplyA(u = rdi, y = rsi)
 *    y[p] = 6 u[p] - u_im - u_ip - u_jm - u_jp - u_km - u_kp   (u = 0 outside)
 *    returns sum_p u[p] * y[p] in xmm0
 *
 *    Missing neighbours are replaced by a load from the centre line and
 *    erased with an all-zero bit mask, so no out-of-bounds access happens
 *    and the arithmetic is identical to a straight scalar evaluation.
 *
 *    registers: r12 = u line start, r13 = y line start,
 *               r14 = 8*nz, r15 = 8*ny*nz,
 *               r10 = i counter (nx .. 1), r11 = j counter (ny .. 1),
 *               r8/r9/rbx/rcx = neighbour line starts,
 *               ymm12..15 = bit masks of the four i/j neighbours,
 *               ymm5 = 6.0, ymm6 = vector dot sum, xmm7 = scalar dot sum.
 * =====================================================================
 */
        .p2align 4
.LapplyA:
        vmovapd .LC_six(%rip), %ymm5           /* 6.0 in 4 lanes */
        movq    -136(%rbp), %r14               /* 8*nz        */
        movq    -144(%rbp), %r15               /* 8*ny*nz     */
        movq    %rdi, %r12
        movq    %rsi, %r13
        movq    -48(%rbp), %r10                /* nx  */
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %xmm7, %xmm7, %xmm7

        .p2align 4
.LapA_i:
        /* mask for the -i neighbour */
        xorl    %eax, %eax
        cmpq    -48(%rbp), %r10                /* first plane ? */
        setne   %al
        negq    %rax
        movq    %rax, -152(%rbp)
        vbroadcastsd -152(%rbp), %ymm12

        /* mask for the +i neighbour */
        xorl    %eax, %eax
        cmpq    $1, %r10                       /* last plane ? */
        setne   %al
        negq    %rax
        movq    %rax, -152(%rbp)
        vbroadcastsd -152(%rbp), %ymm13

        movq    -56(%rbp), %r11                /* ny */

        .p2align 4
.LapA_j:
        /* mask for the -j neighbour */
        xorl    %eax, %eax
        cmpq    -56(%rbp), %r11                /* first line ? */
        setne   %al
        negq    %rax
        movq    %rax, -152(%rbp)
        vbroadcastsd -152(%rbp), %ymm14

        /* mask for the +j neighbour */
        xorl    %eax, %eax
        cmpq    $1, %r11                       /* last line ? */
        setne   %al
        negq    %rax
        movq    %rax, -152(%rbp)
        vbroadcastsd -152(%rbp), %ymm15

        /* neighbour pointers (masked ones point at the centre line) */
        movq    %r12, %r8                       /* -i */
        subq    %r15, %r8
        cmpq    -48(%rbp), %r10
        cmove   %r12, %r8
        movq    %r12, %r9                       /* +i */
        addq    %r15, %r9
        cmpq    $1, %r10
        cmove   %r12, %r9
        movq    %r12, %rbx                      /* -j */
        subq    %r14, %rbx
        cmpq    -56(%rbp), %r11
        cmove   %r12, %rbx
        movq    %r12, %rcx                      /* +j */
        addq    %r14, %rcx
        cmpq    $1, %r11
        cmove   %r12, %rcx

        /* ---------- k = 0 ---------------------------------------- */
        vmovsd  (%r12), %xmm0                   /* u[0] */
        vmovsd  (%r8), %xmm1
        vmovsd  (%r9), %xmm2
        vmovsd  (%rbx), %xmm3
        vmovsd  (%rcx), %xmm4
        vmulsd  %xmm5, %xmm0, %xmm11            /* 6 u[0] */
        vandpd  %xmm12, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm11, %xmm11
        vandpd  %xmm13, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm11, %xmm11
        vandpd  %xmm14, %xmm3, %xmm3
        vsubsd  %xmm3, %xmm11, %xmm11
        vandpd  %xmm15, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm11, %xmm11
        cmpq    $2, -64(%rbp)                   /* nz >= 2 ? */
        jl      .LapA_f0
        vmovsd  8(%r12), %xmm1                  /* u[1] = k+1 */
        vsubsd  %xmm1, %xmm11, %xmm11
.LapA_f0:
        vmovsd  %xmm11, (%r13)                  /* y[0] */
        vmulsd  %xmm11, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm7, %xmm7

        /* ---------- interior k = 1 .. nz-2 ----------------------- */
        movq    -64(%rbp), %rax                 /* nz */
        leaq    -2(%rax), %rax                  /* nzi = nz-2 */
        testq   %rax, %rax
        jle     .LapA_last

        movq    %rax, %rdx
        andq    $-4, %rdx                       /* elements in full vectors */
        shlq    $3, %rdx
        xorl    %edi, %edi
        testq   %rdx, %rdx
        jz      .LapA_tail

        .p2align 4
.LapA_vec:
        vmovupd 8(%r12,%rdi), %ymm0             /* centre */
        vmovupd 0(%r12,%rdi), %ymm8             /* k-1 */
        vmovupd 16(%r12,%rdi), %ymm9            /* k+1 */
        vmovupd 8(%r8,%rdi), %ymm1
        vmovupd 8(%r9,%rdi), %ymm2
        vmovupd 8(%rbx,%rdi), %ymm3
        vmovupd 8(%rcx,%rdi), %ymm4
        vmulpd  %ymm5, %ymm0, %ymm11            /* 6*centre */
        vandpd  %ymm12, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm11, %ymm11
        vandpd  %ymm13, %ymm2, %ymm2
        vsubpd  %ymm2, %ymm11, %ymm11
        vandpd  %ymm14, %ymm3, %ymm3
        vsubpd  %ymm3, %ymm11, %ymm11
        vandpd  %ymm15, %ymm4, %ymm4
        vsubpd  %ymm4, %ymm11, %ymm11
        vsubpd  %ymm8, %ymm11, %ymm11
        vsubpd  %ymm9, %ymm11, %ymm11
        vmovupd %ymm11, 8(%r13,%rdi)            /* store y */
        vmulpd  %ymm11, %ymm0, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6
        addq    $32, %rdi
        cmpq    %rdx, %rdi
        jb      .LapA_vec

.LapA_tail:
        movq    %rax, %rsi
        shlq    $3, %rsi                        /* total interior bytes */
        cmpq    %rsi, %rdi
        jae     .LapA_last

        .p2align 4
.LapA_scal:
        vmovsd  8(%r12,%rdi), %xmm0
        vmovsd  0(%r12,%rdi), %xmm8
        vmovsd  16(%r12,%rdi), %xmm9
        vmovsd  8(%r8,%rdi), %xmm1
        vmovsd  8(%r9,%rdi), %xmm2
        vmovsd  8(%rbx,%rdi), %xmm3
        vmovsd  8(%rcx,%rdi), %xmm4
        vmulsd  %xmm5, %xmm0, %xmm11
        vandpd  %xmm12, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm11, %xmm11
        vandpd  %xmm13, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm11, %xmm11
        vandpd  %xmm14, %xmm3, %xmm3
        vsubsd  %xmm3, %xmm11, %xmm11
        vandpd  %xmm15, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm11, %xmm11
        vsubsd  %xmm8, %xmm11, %xmm11
        vsubsd  %xmm9, %xmm11, %xmm11
        vmovsd  %xmm11, 8(%r13,%rdi)
        vmulsd  %xmm11, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm7, %xmm7
        addq    $8, %rdi
        cmpq    %rsi, %rdi
        jb      .LapA_scal

        /* ---------- k = nz-1 ------------------------------------- */
.LapA_last:
        cmpq    $2, -64(%rbp)                   /* nz >= 2 ? */
        jl      .LapA_lineend
        movq    -136(%rbp), %rdx                /* 8*nz */
        subq    $8, %rdx                        /* offset of the last k */
        vmovsd  (%r12,%rdx), %xmm0              /* u[nz-1] */
        vmovsd  -8(%r12,%rdx), %xmm8            /* u[nz-2] */
        vmovsd  (%r8,%rdx), %xmm1
        vmovsd  (%r9,%rdx), %xmm2
        vmovsd  (%rbx,%rdx), %xmm3
        vmovsd  (%rcx,%rdx), %xmm4
        vmulsd  %xmm5, %xmm0, %xmm11
        vandpd  %xmm12, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm11, %xmm11
        vandpd  %xmm13, %xmm2, %xmm2
        vsubsd  %xmm2, %xmm11, %xmm11
        vandpd  %xmm14, %xmm3, %xmm3
        vsubsd  %xmm3, %xmm11, %xmm11
        vandpd  %xmm15, %xmm4, %xmm4
        vsubsd  %xmm4, %xmm11, %xmm11
        vsubsd  %xmm8, %xmm11, %xmm11           /* - u[nz-2] */
        vmovsd  %xmm11, (%r13,%rdx)
        vmulsd  %xmm11, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm7, %xmm7

.LapA_lineend:
        addq    %r14, %r12
        addq    %r14, %r13
        decq    %r11
        jnz     .LapA_j
        decq    %r10
        jnz     .LapA_i

        /* horizontal sum of the dot product */
        vextractf128 $1, %ymm6, %xmm0
        vaddpd  %xmm0, %xmm6, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm0
        vaddsd  %xmm7, %xmm0, %xmm0
        ret

/* =====================================================================
 * .Linit2
 *    r currently holds A x .  On return:
 *       r = b - r,  p = r,  and r^T r is returned in xmm0.
 * =====================================================================
 */
        .p2align 4
.Linit2:
        movq    -72(%rbp), %r8                  /* b */
        movq    -88(%rbp), %r9                  /* r = A x */
        movq    -96(%rbp), %r10                 /* p */
        movq    -128(%rbp), %r11                /* 8n */
        movq    %r11, %rcx
        andq    $-32, %rcx
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %xmm7, %xmm7, %xmm7
        xorl    %eax, %eax
        testq   %rcx, %rcx
        jz      .Li2_tail
        .p2align 4
.Li2_vec:
        vmovupd (%r8,%rax), %ymm1               /* b */
        vmovupd (%r9,%rax), %ymm2               /* A x */
        vsubpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%r9,%rax)               /* r */
        vmovupd %ymm1, (%r10,%rax)              /* p */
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
 * .Lupdate(x = rdi, p = rsi, r = rdx, q = rcx, alpha = xmm0)
 *    x += alpha*p ; r -= alpha*q ; returns r^T r in xmm0
 * =====================================================================
 */
        .p2align 4
.Lupdate:
        vmovsd  %xmm0, -152(%rbp)
        vbroadcastsd -152(%rbp), %ymm8
        movq    -128(%rbp), %r8                 /* 8n */
        movq    %r8, %r9
        andq    $-32, %r9
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %xmm7, %xmm7, %xmm7
        xorl    %eax, %eax
        testq   %r9, %r9
        jz      .Lu_tail
        .p2align 4
.Lu_vec:
        vmovupd (%rdi,%rax), %ymm0              /* x */
        vmovupd (%rsi,%rax), %ymm1              /* p */
        vmulpd  %ymm8, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%rax)
        vmovupd (%rdx,%rax), %ymm2              /* r */
        vmovupd (%rcx,%rax), %ymm3              /* q */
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
 * .LupdateP(p = rdi, r = rsi, beta = xmm0)
 *    p = r + beta*p
 * =====================================================================
 */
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
        vmovupd (%rdi,%rax), %ymm0              /* p */
        vmovupd (%rsi,%rax), %ymm1              /* r */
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
 * =====================================================================
 */
        .section .rodata
        .align 32
.LC_six:
        .double 6.0
        .double 6.0
        .double 6.0
        .double 6.0

        .section .note.GNU-stack,"",@progbits
