/* ============================================================================
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  Conjugate gradient for the 7-point stencil
 *
 *      A(u)[i,j,k] = 6*u[i,j,k] - u[i-1,j,k] - u[i+1,j,k]
 *                                - u[i,j-1,k] - u[i,j+1,k]
 *                                - u[i,j,k-1] - u[i,j,k+1]
 *  (neighbours outside the grid are simply omitted)
 *
 *  Grid layout:  element (i,j,k) is at index (i*ny + j)*nz + k.
 *  work:  work[0..N-1] = r, work[N..2N-1] = p, work[2N..3N-1] = q
 *         (N = nx*ny*nz)
 *
 *  x86-64, System V AMD64 ABI, GNU assembler, AT&T syntax.
 *  Uses AVX/AVX2, calls nothing.
 * ==========================================================================*/

        .text

/* ---------------------------------------------------------------------------
 * DOT ASLOT, BSLOT
 *   xmm0 = sum_i a[i]*b[i]     (pointers taken from the given stack slots)
 *   scratch: rcx, rax, rdx, rsi, rdi, xmm*, ymm*
 * -------------------------------------------------------------------------*/
        .macro  DOT ASLOT, BSLOT
        movq    \ASLOT(%rsp), %rdi
        movq    \BSLOT(%rsp), %rsi
        movq    40(%rsp), %rcx                 /* N */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rcx, %rax
        shrq    $4, %rax                       /* N/16 */
        jz      .Ldt4\@
        .p2align 4
.Ldt16\@:
        vmovupd (%rdi), %ymm4
        vmovupd 32(%rdi), %ymm5
        vmovupd 64(%rdi), %ymm6
        vmovupd 96(%rdi), %ymm7
        vmulpd  (%rsi), %ymm4, %ymm4
        vmulpd  32(%rsi), %ymm5, %ymm5
        vmulpd  64(%rsi), %ymm6, %ymm6
        vmulpd  96(%rsi), %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %rdi
        addq    $128, %rsi
        decq    %rax
        jne     .Ldt16\@
.Ldt4\@:
        movq    %rcx, %rax
        andq    $15, %rax                      /* N % 16 */
        shrq    $2, %rax
        jz      .Ldtsc\@
.Ldt4l\@:
        vmovupd (%rdi), %ymm4
        vmulpd  (%rsi), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $32, %rdi
        addq    $32, %rsi
        decq    %rax
        jne     .Ldt4l\@
.Ldtsc\@:
        movq    %rcx, %rax
        andq    $3, %rax
        jz      .Ldtsum\@
.Ldtsl\@:
        vmovsd  (%rdi), %xmm4
        vmulsd  (%rsi), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rax
        jne     .Ldtsl\@
.Ldtsum\@:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vmovhlps %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        .endm

/* ---------------------------------------------------------------------------
 * AXPY DSLOT, SSLOT, CSLOT :  dst[i] += scalar * src[i]
 * AXMY DSLOT, SSLOT, CSLOT :  dst[i] -= scalar * src[i]
 * COMB DSLOT, SSLOT, CSLOT :  dst[i]  = src[i] + scalar * dst[i]
 * -------------------------------------------------------------------------*/
        .macro  AXPY DSLOT, SSLOT, CSLOT
        movq    40(%rsp), %rcx
        movq    \DSLOT(%rsp), %rdi
        movq    \SSLOT(%rsp), %rsi
        vbroadcastsd \CSLOT(%rsp), %ymm0
        xorq    %rax, %rax
        movq    %rcx, %rdx
        shrq    $2, %rdx
        jz      .Laxs\@
        .p2align 4
.Laxv\@:
        vmovupd (%rdi,%rax,8), %ymm1
        vmovupd (%rsi,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax,8)
        addq    $4, %rax
        decq    %rdx
        jne     .Laxv\@
.Laxs\@:
        cmpq    %rcx, %rax
        jae     .Laxd\@
        vmovsd  (%rdi,%rax,8), %xmm1
        vmovsd  (%rsi,%rax,8), %xmm2
        vmulsd  \CSLOT(%rsp), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        incq    %rax
        jmp     .Laxs\@
.Laxd\@:
        .endm

        .macro  AXMY DSLOT, SSLOT, CSLOT
        movq    40(%rsp), %rcx
        movq    \DSLOT(%rsp), %rdi
        movq    \SSLOT(%rsp), %rsi
        vbroadcastsd \CSLOT(%rsp), %ymm0
        xorq    %rax, %rax
        movq    %rcx, %rdx
        shrq    $2, %rdx
        jz      .Lams\@
        .p2align 4
.Lamv\@:
        vmovupd (%rdi,%rax,8), %ymm1
        vmovupd (%rsi,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax,8)
        addq    $4, %rax
        decq    %rdx
        jne     .Lamv\@
.Lams\@:
        cmpq    %rcx, %rax
        jae     .Lamd\@
        vmovsd  (%rdi,%rax,8), %xmm1
        vmovsd  (%rsi,%rax,8), %xmm2
        vmulsd  \CSLOT(%rsp), %xmm2, %xmm2
        vsubsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        incq    %rax
        jmp     .Lams\@
.Lamd\@:
        .endm

        .macro  COMB DSLOT, SSLOT, CSLOT
        movq    40(%rsp), %rcx
        movq    \DSLOT(%rsp), %rdi
        movq    \SSLOT(%rsp), %rsi
        vbroadcastsd \CSLOT(%rsp), %ymm0
        xorq    %rax, %rax
        movq    %rcx, %rdx
        shrq    $2, %rdx
        jz      .Lcbs\@
        .p2align 4
.Lcbv\@:
        vmovupd (%rdi,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%rsi,%rax,8), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi,%rax,8)
        addq    $4, %rax
        decq    %rdx
        jne     .Lcbv\@
.Lcbs\@:
        cmpq    %rcx, %rax
        jae     .Lcbd\@
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  \CSLOT(%rsp), %xmm1, %xmm1
        vmovsd  (%rsi,%rax,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi,%rax,8)
        incq    %rax
        jmp     .Lcbs\@
.Lcbd\@:
        .endm

/* ---------------------------------------------------------------------------
 * MATVEC DSLOT, SSLOT :  dst = A(src) over all grid points
 *
 * Strategy per (i,j) line (contiguous chunk of nz doubles):
 *   - a missing neighbour is replaced by the value itself and the number of
 *     missing neighbours is added to the diagonal, which cancels exactly;
 *   - the k = 0 and k = nz-1 elements are done with scalar code (several k
 *     dependences at the boundaries), the k = 1 .. nz-2 elements with 4-wide
 *     vectors plus a scalar tail.
 *
 * r12=nx, r13=ny, r14=nz are read only; everything else is scratch.
 * -------------------------------------------------------------------------*/
        .macro  MATVEC DSLOT, SSLOT
        leaq    0(,%r14,8), %rbx               /* 8*nz   (j stride)     */
        movq    %r13, %rbp
        imulq   %r14, %rbp                     /* ny*nz                 */
        shlq    $3, %rbp                       /* 8*ny*nz (i stride)    */

        movq    \SSLOT(%rsp), %rdi             /* source row base       */
        movq    \DSLOT(%rsp), %rsi             /* destination row base  */

        xorq    %rcx, %rcx                     /* i = 0                 */
.Lmi\@:
        xorq    %rdx, %rdx                     /* j = 0                 */
.Lmj\@:
        /* ---- number of missing in-plane neighbours + 6 ---- */
        xorl    %r11d, %r11d
        testq   %rcx, %rcx
        jne     .Lmn1\@
        incl    %r11d
.Lmn1\@:
        leaq    1(%rcx), %rax
        cmpq    %r12, %rax
        jne     .Lmn2\@
        incl    %r11d
.Lmn2\@:
        testq   %rdx, %rdx
        jne     .Lmn3\@
        incl    %r11d
.Lmn3\@:
        leaq    1(%rdx), %rax
        cmpq    %r13, %rax
        jne     .Lmn4\@
        incl    %r11d
.Lmn4\@:
        addl    $6, %r11d
        vcvtsi2sdl %r11d, %xmm0, %xmm0
        vmovsd  %xmm0, 80(%rsp)
        vbroadcastsd 80(%rsp), %ymm0

        /* ---- neighbour row pointers (self if outside) ---- */
        movq    %rdi, %r9                      /* j-1 */
        movq    %rdi, %r10                     /* j+1 */
        testq   %rdx, %rdx
        je      .Lmjm\@
        subq    %rbx, %r9
.Lmjm\@:
        leaq    1(%rdx), %rax
        cmpq    %r13, %rax
        je      .Lmjp\@
        addq    %rbx, %r10
.Lmjp\@:
        movq    %rdi, %rax                     /* i-1 */
        movq    %rdi, %r8                      /* i+1 */
        testq   %rcx, %rcx
        je      .Lmim\@
        subq    %rbp, %rax
.Lmim\@:
        leaq    1(%rcx), %r11
        cmpq    %r12, %r11
        je      .Lmip\@
        addq    %rbp, %r8
.Lmip\@:

        /* ---------------- element k = 0 ---------------- */
        vmovsd  80(%rsp), %xmm1
        vaddsd  88(%rsp), %xmm1, %xmm1         /* +1 : k-1 missing      */
        cmpq    $1, %r14
        jne     .Le0a\@
        vaddsd  88(%rsp), %xmm1, %xmm1         /* +1 : k+1 missing too  */
.Le0a\@:
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vsubsd  (%rax), %xmm2, %xmm2           /* i-1 */
        vsubsd  (%r8), %xmm2, %xmm2            /* i+1 */
        vsubsd  (%r9), %xmm2, %xmm2            /* j-1 */
        vsubsd  (%r10), %xmm2, %xmm2           /* j+1 */
        vsubsd  (%rdi), %xmm2, %xmm2           /* k-1 : missing -> own value */
        cmpq    $1, %r14
        je      .Le0b\@
        vsubsd  8(%rdi), %xmm2, %xmm2          /* k+1 */
        jmp     .Le0c\@
.Le0b\@:
        vsubsd  (%rdi), %xmm2, %xmm2           /* k+1 : missing -> own value */
.Le0c\@:
        vmovsd  %xmm2, (%rsi)

        /* ---------------- elements k = 1 .. nz-2 ---------------- */
        cmpq    $3, %r14
        jb      .Lmend\@
        movq    $1, %r11                       /* k = 1 */
        leaq    -2(%r14), %r15
        shrq    $2, %r15                       /* number of full vectors */
        testq   %r15, %r15
        je      .Lmtailo\@
        .p2align 4
.Lmvec\@:
        vmovupd (%rdi,%r11,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%rax,%r11,8), %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1            /* i-1 */
        vmovupd (%r8,%r11,8), %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1            /* i+1 */
        vmovupd (%r9,%r11,8), %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1            /* j-1 */
        vmovupd (%r10,%r11,8), %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1            /* j+1 */
        vmovupd -8(%rdi,%r11,8), %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1            /* k-1 */
        vmovupd 8(%rdi,%r11,8), %ymm2
        vsubpd  %ymm2, %ymm1, %ymm1            /* k+1 */
        vmovupd %ymm1, (%rsi,%r11,8)
        addq    $4, %r11
        decq    %r15
        jne     .Lmvec\@
.Lmtailo\@:
        leaq    -1(%r14), %r15                 /* (nz-1) - k = left over */
        subq    %r11, %r15
        jle     .Lmend\@
        .p2align 4
.Lmtail\@:
        vmovsd  (%rdi,%r11,8), %xmm1
        vmulsd  80(%rsp), %xmm1, %xmm1
        vsubsd  (%rax,%r11,8), %xmm1, %xmm1    /* i-1 */
        vsubsd  (%r8,%r11,8), %xmm1, %xmm1     /* i+1 */
        vsubsd  (%r9,%r11,8), %xmm1, %xmm1     /* j-1 */
        vsubsd  (%r10,%r11,8), %xmm1, %xmm1    /* j+1 */
        vsubsd  -8(%rdi,%r11,8), %xmm1, %xmm1  /* k-1 */
        vsubsd  8(%rdi,%r11,8), %xmm1, %xmm1   /* k+1 */
        vmovsd  %xmm1, (%rsi,%r11,8)
        incq    %r11
        decq    %r15
        jne     .Lmtail\@
.Lmend\@:

        /* ---------------- element k = nz-1 (nz >= 2) ---------------- */
        cmpq    $2, %r14
        jb      .Lmnext\@
        vmovsd  80(%rsp), %xmm1
        vaddsd  88(%rsp), %xmm1, %xmm1         /* +1 : k+1 missing */
        leaq    -1(%r14), %r15                 /* index nz-1 */
        vmovsd  (%rdi,%r15,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vsubsd  (%rax,%r15,8), %xmm2, %xmm2    /* i-1 */
        vsubsd  (%r8,%r15,8), %xmm2, %xmm2     /* i+1 */
        vsubsd  (%r9,%r15,8), %xmm2, %xmm2     /* j-1 */
        vsubsd  (%r10,%r15,8), %xmm2, %xmm2    /* j+1 */
        vsubsd  -8(%rdi,%r15,8), %xmm2, %xmm2  /* k-1 */
        vsubsd  (%rdi,%r15,8), %xmm2, %xmm2    /* k+1 : missing -> own value */
        vmovsd  %xmm2, (%rsi,%r15,8)
.Lmnext\@:
        addq    %rbx, %rdi
        addq    %rbx, %rsi
        incq    %rdx
        cmpq    %r13, %rdx
        jb      .Lmj\@
        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Lmi\@
        .endm

/* =========================================================================-
 *  the exported function
 * ==========================================================================*/
        .p2align 4
        .globl  cg
        .type   cg, @function
cg:
        movq    8(%rsp), %r10                  /* work (7th argument) */

        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $96, %rsp

        movq    %rdi, %r12                     /* nx */
        movq    %rsi, %r13                     /* ny */
        movq    %rdx, %r14                     /* nz */
        movq    %r8,  0(%rsp)                  /* b */
        movq    %r9,  8(%rsp)                  /* x */
        movq    %r10, 16(%rsp)                 /* r  = work      */
        movq    %rcx, 56(%rsp)                 /* iters */

        movq    %rdi, %rax
        imulq   %rsi, %rax
        imulq   %rdx, %rax                     /* N = nx*ny*nz */
        movq    %rax, 40(%rsp)

        leaq    (%r10,%rax,8), %rdx            /* work + N  (p) */
        movq    %rdx, 24(%rsp)
        leaq    (%rdx,%rax,8), %rdx            /* work + 2N (q) */
        movq    %rdx, 32(%rsp)

        movabsq $0x3FF0000000000000, %rdx      /* 1.0 */
        movq    %rdx, 88(%rsp)

        /* ---- q = A(x) ;  r = b - A(x) ;  p = r ---- */
        MATVEC  32, 8

        movq    40(%rsp), %rcx
        movq    0(%rsp), %rdi                  /* b   */
        movq    32(%rsp), %rsi                 /* A(x)*/
        movq    16(%rsp), %rdx                 /* r   */
        movq    24(%rsp), %r8                  /* p   */
        xorq    %r9, %r9
        movq    %rcx, %r10
        shrq    $2, %r10
        jz      .Lrptl
        .p2align 4
.Lrpv:
        vmovupd (%rdi,%r9,8), %ymm0
        vmovupd (%rsi,%r9,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%r9,8)
        vmovupd %ymm0, (%r8,%r9,8)
        addq    $4, %r9
        decq    %r10
        jne     .Lrpv
.Lrptl:
        cmpq    %rcx, %r9
        jae     .Lrpd
        vmovsd  (%rdi,%r9,8), %xmm0
        vmovsd  (%rsi,%r9,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%r9,8)
        vmovsd  %xmm0, (%r8,%r9,8)
        incq    %r9
        jmp     .Lrptl
.Lrpd:

        /* ---- rr = r.r ---- */
        DOT     16, 16
        vmovsd  %xmm0, 48(%rsp)

        /* ==================== iterations ==================== */
        .p2align 4
.Liter:
        movq    56(%rsp), %rax
        testq   %rax, %rax
        jle     .Ldone

        MATVEC  32, 24                         /* q = A(p)          */
        DOT     24, 32                         /* p.q               */
        vmovsd  48(%rsp), %xmm1                /* rr                */
        vdivsd  %xmm0, %xmm1, %xmm2            /* alpha = rr / (p.q)*/
        vmovsd  %xmm2, 64(%rsp)                /* alpha             */

        AXPY    8, 24, 64                      /* x += alpha*p      */
        AXMY    16, 32, 64                     /* r -= alpha*q      */

        DOT     16, 16                         /* rr_new = r.r      */
        vmovsd  %xmm0, 72(%rsp)                /* keep rr_new       */
        vdivsd  48(%rsp), %xmm0, %xmm1         /* beta = rr_new/rr  */
        vmovsd  %xmm1, 64(%rsp)                /* beta              */

        COMB    24, 16, 64                     /* p = r + beta*p    */

        vmovsd  72(%rsp), %xmm0
        vmovsd  %xmm0, 48(%rsp)                /* rr = rr_new       */

        movq    56(%rsp), %rax
        decq    %rax
        movq    %rax, 56(%rsp)
        jmp     .Liter

        /* ==================== epilogue ==================== */
.Ldone:
        vmovsd  48(%rsp), %xmm0
        vzeroupper
        addq    $96, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   cg, .-cg
        .section .note.GNU-stack,"",@progbits
