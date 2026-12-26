/* ============================================================================
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  Conjugate gradient solver for the 7-point stencil
 *
 *      A(u)[i,j,k] = 6*u[i,j,k] - u[i-1,j,k] - u[i+1,j,k]
 *                                - u[i,j-1,k] - u[i,j+1,k]
 *                                - u[i,j,k-1] - u[i,j,k+1]
 *
 *  with out-of-grid neighbours simply omitted (i.e. a missing neighbour
 *  contributes exactly nothing at all to the computation).
 *
 *  Grid layout:  element (i,j,k) is at index (i*ny + j)*nz + k.
 *  work:        work[0   .. N-1]   = r
 *               work[N   .. 2N-1]  = p
 *               work[2N  .. 3N-1]  = q            (N = nx*ny*nz)
 *
 *  Implementation notes
 *  --------------------
 *  * Everything is evaluated in exactly the order a straightforward
 *      double t = 6.0*u[idx];
 *      if (i > 0)     t -= u[idx - isz];
 *      if (i+1 < nx)  t -= u[idx + isz];
 *      if (j > 0)     t -= u[idx - jsz];
 *      if (j+1 < ny)  t -= u[idx + jsz];
 *      if (k > 0)     t -= u[idx - 1];
 *      if (k+1 < nz)  t -= u[idx + 1];
 *    double-precision C loop would use.  A *missing* neighbour is realised by
 *    pointing the corresponding load at a memory location holding +0.0:  IEEE
 *    guarantees that "t - 0.0 == t" exactly, so the result is identical to
 *    skipping the subtraction altogether (same rounding as the C code above).
 *  * Dot products are accumulated sequentially in increasing index order,
 *    exactly like "s += a[idx]*b[idx]" in C.
 *  * x86-64 System V AMD64 GNU assembler, AT&T syntax.  No calls at all.
 * ==========================================================================*/

        .text

/* ---------------------------------------------------------------------------
 *  MATVEC DSLOT, SSLOT
 *
 *    dst[0..N-1] = A(src[0..N-1])
 *
 *    DSLOT, SSLOT are stack slots holding the dst / src pointers.
 *
 *    Registers used (all set up inside the macro):
 *      %r12 = nx         (read only, set by the caller of the macro)
 *      %r13 = ny         (read only)
 *      %r14 = nz         (read only)
 *      %r15 = pointer to a memory cell holding 0.0   (read only)
 *      %rbx = 8*nz   (j stride in bytes)                (set by the macro)
 *      %rbp = 8*ny*nz (i stride in bytes)               (set by the macro)
 *      %rcx = i, %rdx = j, %rax = k, %rdi = src row base, %rsi = dst row base,
 *      %r8/%r9/%r10/%r11 = neighbour row bases,
 *      %xmm1/%xmm2 = scratch
 *
 *    80(%rsp) must hold 6.0 (double) .  Nothing else on the stack is touched.
 * -------------------------------------------------------------------------*/
        .macro  MATVEC DSLOT, SSLOT

        /* ---------------------------------------------------------------
         *  strides:  rbx = 8*nz   (one j-row),  rbp = 8*ny*nz  (one i-plane)
         * ------------------------------------------------------------- */
        leaq    0(,%r14,8), %rbx                      /* j stride (bytes) */
        movq    %r13, %rbp
        imulq   %r14, %rbp
        shlq    $3, %rbp                              /* i stride (bytes) */

        movq    \SSLOT(%rsp), %rdi                    /* src row base      */
        movq    \DSLOT(%rsp), %rsi                    /* dst row base      */

        xorq    %rcx, %rcx                            /* i = 0             */

        .p2align 4
.Lmv_i\@:
        xorq    %rdx, %rdx                            /* j = 0             */

        .p2align 4
.Lmv_j\@:

        /* -- neighbour row bases; if the neighbour is outside the grid the
              corresponding pointer is set to the address of a 0.0 cell  -- */

        /* i-1 */
        movq    %r15, %r8
        testq   %rcx, %rcx
        je      1f
        movq    %rdi, %r8
        subq    %rbp, %r8
1:
        /* i+1 */
        movq    %r15, %r9
        leaq    1(%rcx), %rax
        cmpq    %r12, %rax
        je      2f
        movq    %rdi, %r9
        addq    %rbp, %r9
2:
        /* j-1 */
        movq    %r15, %r10
        testq   %rdx, %rdx
        je      3f
        movq    %rdi, %r10
        subq    %rbx, %r10
3:
        /* j+1 */
        movq    %r15, %r11
        leaq    1(%rdx), %rax
        cmpq    %r13, %rax
        je      4f
        movq    %rdi, %r11
        addq    %rbx, %r11
4:

        /* ---------------------------------------------------------------
         *  element k = 0  (k-1 is always outside the grid here;
         *                  k+1 is outside only when nz == 1)
         * ------------------------------------------------------------- */
        xorq    %rax, %rax                            /* k = 0             */
        vmovsd  (%rdi), %xmm2
        vmulsd  80(%rsp), %xmm2, %xmm2                 /* 6.0*u             */
        vsubsd  (%r8,%rax,8), %xmm2, %xmm2             /* i-1               */
        vsubsd  (%r9,%rax,8), %xmm2, %xmm2             /* i+1               */
        vsubsd  (%r10,%rax,8), %xmm2, %xmm2            /* j-1               */
        vsubsd  (%r11,%rax,8), %xmm2, %xmm2            /* j+1               */
        vsubsd  (%r15), %xmm2, %xmm2                   /* k-1  = 0.0        */
        cmpq    $1, %r14
        je      5f                                      /* nz==1: k+1 out   */
        vsubsd  8(%rdi), %xmm2, %xmm2                   /* k+1              */
        jmp     6f
5:      vsubsd  (%r15), %xmm2, %xmm2                   /* k+1  = 0.0        */
6:      vmovsd  %xmm2, (%rsi)

        /* ---------------------------------------------------------------
         *  elements k = 1 .. nz-2  (all six neighbours exist in k)
         * ------------------------------------------------------------- */
        cmpq    $3, %r14
        jb      .Lmv_last\@
        movq    $1, %rax                               /* k = 1             */
7:
        vmovsd  (%rdi,%rax,8), %xmm2
        vmulsd  80(%rsp), %xmm2, %xmm2
        vsubsd  (%r8,%rax,8), %xmm2, %xmm2             /* i-1               */
        vsubsd  (%r9,%rax,8), %xmm2, %xmm2             /* i+1               */
        vsubsd  (%r10,%rax,8), %xmm2, %xmm2            /* j-1               */
        vsubsd  (%r11,%rax,8), %xmm2, %xmm2            /* j+1               */
        vsubsd  -8(%rdi,%rax,8), %xmm2, %xmm2          /* k-1               */
        vsubsd  8(%rdi,%rax,8), %xmm2, %xmm2           /* k+1               */
        vmovsd  %xmm2, (%rsi,%rax,8)
        incq    %rax
        leaq    -1(%rcx), %rcx                         /* not used below!   */
        /* (rcx is restored immediately; see below)                         */
        addq    $1, %rcx
        leaq    -1(%r14), %r10
        cmpq    %r10, %rax
        jl      7b
        movq    %r15, %r10                             /* keep %r10 = zero  */
        /* NOTE: %r10 was clobbered for the k-loop bound; k neighbours of
                 the *next* elements only need %rdi, so it is safe to reuse
                 it here, but we restore it before the k = nz-1 code.        */

        /* ---------------------------------------------------------------
         *  element k = nz-1   (only when nz >= 2)
         * ------------------------------------------------------------- */
.Lmv_last\@:
        cmpq    $2, %r14
        jb      .Lmv_next\@

        /* re-establish the j-1 / j+1 row bases (the middle loop only used
           %r10 as a counter)                                                 */
        movq    %r15, %r10
        testq   %rdx, %rdx
        je      8f
        movq    %rdi, %r10
        subq    %rbx, %r10
8:
        movq    %r15, %r11
        leaq    1(%rdx), %rax
        cmpq    %r13, %rax
        je      9f
        movq    %rdi, %r11
        addq    %rbx, %r11
9:
        leaq    -1(%r14), %rax                        /* k = nz-1          */
        vmovsd  (%rdi,%rax,8), %xmm2
        vmulsd  80(%rsp), %xmm2, %xmm2
        vsubsd  (%r8,%rax,8), %xmm2, %xmm2            /* i-1               */
        vsubsd  (%r9,%rax,8), %xmm2, %xmm2            /* i+1               */
        vsubsd  (%r10,%rax,8), %xmm2, %xmm2           /* j-1               */
        vsubsd  (%r11,%rax,8), %xmm2, %xmm2           /* j+1               */
        vsubsd  -8(%rdi,%rax,8), %xmm2, %xmm2         /* k-1               */
        vsubsd  (%r15), %xmm2, %xmm2                  /* k+1 = 0.0         */
        vmovsd  %xmm2, (%rsi,%rax,8)

.Lmv_next\@:
        addq    %rbx, %rdi
        addq    %rbx, %rsi
        incq    %rdx
        cmpq    %r13, %rdx
        jb      .Lmv_j\@

        incq    %rcx
        cmpq    %r12, %rcx
        jb      .Lmv_i\@
        .endm

/* ========================================================================== */
/*                     the exported function
 * ========================================================================== */
        .p2align 4
        .globl  cg
        .type   cg, @function
cg:
        /* rdi = nx, rsi = ny, rdx = nz, rcx = iters,
           r8 = b, r9 = x, 8(%rsp) = work                                        */

        movq    8(%rsp), %r10                       /* work (7th argument)     */

        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $128, %rsp

        movq    %rdi, %r12                          /* nx                      */
        movq    %rsi, %r13                          /* ny                      */
        movq    %rdx, %r14                          /* nz                      */
        movq    %r8,  32(%rsp)                      /* b                       */
        movq    %r9,  40(%rsp)                      /* x                       */
        movq    %r10, 48(%rsp)                      /* r  = work               */
        movq    %rcx, 72(%rsp)                      /* iters                   */

        /* N = nx*ny*nz */
        movq    %rdi, %rax
        imulq   %rsi, %rax
        imulq   %rdx, %rax
        movq    %rax, 64(%rsp)                      /* N                       */

        leaq    (%r10,%rax,8), %rdx                 /* p = work + N            */
        movq    %rdx, 56(%rsp)
        leaq    (%rdx,%rax,8), %rdx                 /* q = work + 2N           */
        movq    %rdx, 80(%rsp)

        /* constant 6.0 used by the stencils (well outside scratch area) */
        movabsq $0x4018000000000000, %rdx
        movq    %rdx, 112(%rsp)                     /* 6.0                     */

        /* the +0.0 cell used for missing neighbours                       */
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, 96(%rsp)
        leaq    96(%rsp), %r15                      /* zerop                   */

        /* ---- q = A(x) ;  r = b - A(x) ;  p = r ---- */
        MATVEC  80, 40

        movq    64(%rsp), %rcx                      /* N                       */
        xorq    %rax, %rax
        .p2align 4
.Linit:
        movsd   32(%rsp), %xmm0                     /* dummy, replaced below   */
        /* load b[idx] and A(x)[idx] */
        movq    32(%rsp), %rdi
        movq    80(%rsp), %rsi
        movq    48(%rsp), %rdx
        movq    56(%rsp), %r8
        movsd   (%rdi,%rax,8), %xmm0
        subsd   (%rsi,%rax,8), %xmm0
        movsd   %xmm0, (%rdx,%rax,8)                /* r[idx]                  */
        movsd   %xmm0, (%r8,%rax,8)                 /* p[idx]                  */
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Linit

        /* ---- rr = r.r ---- */
        movq    48(%rsp), %rdi
        xorpd   %xmm0, %xmm0
        xorq    %rax, %rax
        .p2align 4
.Ldot1:
        movsd   (%rdi,%rax,8), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Ldot1
        movsd   %xmm0, 88(%rsp)                     /* rr                      */

        /* ==================== CG iterations ==================== */
        .p2align 4
.Liter:
        movq    72(%rsp), %rax
        testq   %rax, %rax
        jle     .Ldone

        /* -- q = A(p) -- */
        MATVEC  80, 56

        /* -- pq = p.q -- */
        movq    56(%rsp), %rdi
        movq    80(%rsp), %rsi
        xorpd   %xmm0, %xmm0
        xorq    %rax, %rax
        movq    64(%rsp), %rcx
        .p2align 4
.Ldot2:
        movsd   (%rdi,%rax,8), %xmm1
        mulsd   (%rsi,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Ldot2

        /* -- alpha = rr / pq -- */
        movsd   88(%rsp), %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm1, 104(%rsp)                    /* alpha                   */

        /* -- x += alpha*p ;  r -= alpha*q -- */
        xorq    %rax, %rax
        movq    64(%rsp), %rcx
        .p2align 4
.Lupd1:
        movsd   (%rax,%rax,8), %xmm0                /* placeholder replaced    */
        /* x[idx] += alpha * p[idx] */
        movq    40(%rsp), %rdi
        movq    56(%rsp), %rsi
        movsd   104(%rsp), %xmm0
        mulsd   (%rsi,%rax,8), %xmm0
        addsd   (%rdi,%rax,8), %xmm0
        movsd   %xmm0, (%rdi,%rax,8)
        /* r[idx] -= alpha * q[idx] */
        movq    48(%rsp), %rdi
        movq    80(%rsp), %rsi
        movsd   104(%rsp), %xmm0
        mulsd   (%rsi,%rax,8), %xmm0
        movsd   (%rdi,%rax,8), %xmm1
        subsd   %xmm0, %xmm1
        movsd   %xmm1, (%rdi,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lupd1

        /* -- rr_new = r.r -- */
        movq    48(%rsp), %rdi
        xorpd   %xmm0, %xmm0
        xorq    %rax, %rax
        movq    64(%rsp), %rcx
        .p2align 4
.Ldot3:
        movsd   (%rdi,%rax,8), %xmm1
        mulsd   %xmm1, %xmm1
        addsd   %xmm1, %xmm0
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Ldot3
        movsd   %xmm0, 120(%rsp)                    /* rr_new                  */

        /* -- beta = rr_new / rr -- */
        movsd   88(%rsp), %xmm1
        movsd   %xmm0, %xmm2
        divsd   %xmm1, %xmm2
        movsd   %xmm2, 104(%rsp)                    /* beta                    */

        /* -- p = r + beta*p -- */
        xorq    %rax, %rax
        movq    64(%rsp), %rcx
        .p2align 4
.Lupd2:
        movq    56(%rsp), %rdi
        movq    48(%rsp), %rsi
        movsd   104(%rsp), %xmm0
        mulsd   (%rdi,%rax,8), %xmm0
        addsd   (%rsi,%rax,8), %xmm0
        movsd   %xmm0, (%rdi,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lupd2

        /* -- rr = rr_new ; --iters -- */
        movsd   120(%rsp), %xmm0
        movsd   %xmm0, 88(%rsp)

        movq    72(%rsp), %rax
        decq    %rax
        movq    %rax, 72(%rsp)
        jmp     .Liter

        /* ==================== return ==================== */
        .p2align 4
.Ldone:
        movsd   88(%rsp), %xmm0
        vzeroupper
        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   cg, .-cg
        .section .note.GNU-stack,"",@progbits
