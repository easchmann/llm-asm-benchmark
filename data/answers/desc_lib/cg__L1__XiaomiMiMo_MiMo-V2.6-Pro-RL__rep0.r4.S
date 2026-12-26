/* ============================================================================
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  Conjugate gradient iteration for the 7-point Laplacian stencil
 *
 *      A(u)[i,j,k] = 6*u[i,j,k]
 *                    - u[i-1,j,k] - u[i+1,j,k]
 *                    - u[i,j-1,k] - u[i,j+1,k]
 *                    - u[i,j,k-1] - u[i,j,k+1]
 *
 *  Neighbours outside the grid 0..nx-1,0..ny-1,0..nz-1 are left out.
 *  Element (i,j,k) lives at index (i*ny + j)*nz + k.  N = nx*ny*nz.
 *
 *      work[0   .. N-1]  = r
 *      work[N   .. 2N-1] = p
 *      work[2N  .. 3N-1] = q
 *
 *  x86-64 System V ABI, GNU assembler (AT&T), AVX/AVX2 only, no AVX-512,
 *  no calls at all.
 * ==========================================================================*/

        .text

/* ---------------------------------------------------------------------------
 *  MATVEC SRCSLOT, DSTSLOT
 *
 *      dst[0 .. N-1] = A(src[0 .. N-1])
 *
 *  SRCSLOT / DSTSLOT are byte offsets of stack slots holding the src / dst base
 *  pointers.  Requires %r12 = nx, %r13 = ny, %r14 = nz, 96(%rsp) = 6.0.
 *  Clobbers: %rax %rbx %rcx %rdx %rbp %rsi %rdi %r8 %r9 %r10 %r11 %r15 and
 *  %ymm0 %ymm1 %ymm8..%ymm12, %xmm0 %xmm1.  Keeps %r12,%r13,%r14.
 *
 *  Every neighbour pointer is   base = row +- (stride & mask),  mask in {0,-1}:
 *  a missing neighbour contributes a masked 0.0 (no effect at all) and no
 *  address outside the arrays is ever touched (stride & 0 == 0 keeps the
 *  pointer inside the array).  The k-loops are vectorised with AVX and the
 *  dots are accumulated sequentially in index order.
 * -------------------------------------------------------------------------*/
        .macro  MATVEC SRCSLOT, DSTSLOT

        /* ---------- strides ---------- */
        leaq    (,%r14,8), %rbx                 /* j stride = 8*nz         */
        movq    %r13, %rbp
        imulq   %r14, %rbp
        leaq    (,%rbp,8), %rbp                 /* i stride = 8*ny*nz      */

        movq    \SRCSLOT(%rsp), %rsi            /* src row pointer         */
        movq    \DSTSLOT(%rsp), %rdi            /* dst row pointer         */

        vbroadcastsd 96(%rsp), %ymm12           /* 6.0                     */

        xorq    %rcx, %rcx                      /* i = 0                   */

        .p2align 4
1:      /* -------------------- i loop -------------------- */

        /* neighbour row i-1 */
        xorq    %rax, %rax
        testq   %rcx, %rcx
        setne   %al
        negq    %rax                            /* mask: 0 or -1           */
        movq    %rax, 112(%rsp)
        vbroadcastsd 112(%rsp), %ymm8
        andq    %rbp, %rax                      /* delta: 0 or i stride    */
        movq    %rsi, %r8
        subq    %rax, %r8

        /* neighbour row i+1 */
        xorq    %rax, %rax
        leaq    1(%rcx), %r15
        cmpq    %r12, %r15
        setb    %al                             /* i+1 < nx                */
        negq    %rax
        movq    %rax, 112(%rsp)
        vbroadcastsd 112(%rsp), %ymm9
        andq    %rbp, %rax
        movq    %rsi, %r9
        addq    %rax, %r9

        xorq    %rdx, %rdx                      /* j = 0                   */

        .p2align 4
2:      /* -------------------- j loop -------------------- */

        /* neighbour row j-1 */
        xorq    %rax, %rax
        testq   %rdx, %rdx
        setne   %al
        negq    %rax
        movq    %rax, 112(%rsp)
        vbroadcastsd 112(%rsp), %ymm10
        andq    %rbx, %rax
        movq    %rsi, %r10
        subq    %rax, %r10

        /* neighbour row j+1 */
        xorq    %rax, %rax
        leaq    1(%rdx), %r15
        cmpq    %r13, %r15
        setb    %al                             /* j+1 < ny                */
        negq    %rax
        movq    %rax, 112(%rsp)
        vbroadcastsd 112(%rsp), %ymm11
        andq    %rbx, %rax
        movq    %rsi, %r11
        addq    %rax, %r11

        cmpq    $2, %r14
        jb      5f                              /* nz == 1                 */

        /* ------------------- k = 0 ------------------- */
        vmovsd  (%rsi), %xmm0
        vmulsd  96(%rsp), %xmm0, %xmm0          /* 6*u                     */
        vmovsd  (%r8), %xmm1
        vandpd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0             /* i-1                     */
        vmovsd  (%r9), %xmm1
        vandpd  %xmm9, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0             /* i+1                     */
        vmovsd  (%r10), %xmm1
        vandpd  %xmm10, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0             /* j-1                     */
        vmovsd  (%r11), %xmm1
        vandpd  %xmm11, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0             /* j+1                     */
                                                /* k-1 does not exist      */
        vmovsd  8(%rsi), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0             /* k+1                     */
        vmovsd  %xmm0, (%rdi)

        /* --------------- vector k = 1 .. nz-2 --------------- */
        leaq    -5(%r14), %r15                  /* last bulk start k       */
        movq    $1, %rax
        cmpq    %r15, %rax
        jg      7f
        .p2align 4
3:      vmovupd (%rsi,%rax,8), %ymm0
        vmulpd  %ymm12, %ymm0, %ymm0            /* 6*u                     */
        vmovupd (%r8,%rax,8), %ymm1
        vandpd  %ymm8, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0             /* i-1                     */
        vmovupd (%r9,%rax,8), %ymm1
        vandpd  %ymm9, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0             /* i+1                     */
        vmovupd (%r10,%rax,8), %ymm1
        vandpd  %ymm10, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0             /* j-1                     */
        vmovupd (%r11,%rax,8), %ymm1
        vandpd  %ymm11, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0             /* j+1                     */
        vmovupd -8(%rsi,%rax,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0             /* k-1                     */
        vmovupd 8(%rsi,%rax,8), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0             /* k+1                     */
        vmovupd %ymm0, (%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jle     3b

        /* ------------- scalar tail k <= nz-2 ------------- */
7:      leaq    -2(%r14), %r15                  /* last interior k         */
        cmpq    %r15, %rax
        jg      6f
        .p2align 4
4:      vmovsd  (%rsi,%rax,8), %xmm0
        vmulsd  96(%rsp), %xmm0, %xmm0
        vmovsd  (%r8,%rax,8), %xmm1
        vandpd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r9,%rax,8), %xmm1
        vandpd  %xmm9, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r10,%rax,8), %xmm1
        vandpd  %xmm10, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r11,%rax,8), %xmm1
        vandpd  %xmm11, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  -8(%rsi,%rax,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0             /* k-1                     */
        vmovsd  8(%rsi,%rax,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0             /* k+1                     */
        vmovsd  %xmm0, (%rdi,%rax,8)
        incq    %rax
        cmpq    %r15, %rax
        jle     4b

        /* ------------------- k = nz-1 ------------------- */
6:      leaq    -1(%r14), %rax
        vmovsd  (%rsi,%rax,8), %xmm0
        vmulsd  96(%rsp), %xmm0, %xmm0
        vmovsd  (%r8,%rax,8), %xmm1
        vandpd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r9,%rax,8), %xmm1
        vandpd  %xmm9, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r10,%rax,8), %xmm1
        vandpd  %xmm10, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r11,%rax,8), %xmm1
        vandpd  %xmm11, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  -8(%rsi,%rax,8), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0             /* k-1                     */
                                                /* k+1 does not exist      */
        vmovsd  %xmm0, (%rdi,%rax,8)
        jmp     8f

        /* ------------------- nz == 1 ------------------- */
5:      vmovsd  (%rsi), %xmm0
        vmulsd  96(%rsp), %xmm0, %xmm0
        vmovsd  (%r8), %xmm1
        vandpd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r9), %xmm1
        vandpd  %xmm9, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r10), %xmm1
        vandpd  %xmm10, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r11), %xmm1
        vandpd  %xmm11, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)

        /* ---------------- next (j, i) ---------------- */
8:      addq    %rbx, %rsi                      /* row (i, j+1, 0)         */
        addq    %rbx, %rdi
        addq    %rbx, %r8                       /* row (i-1,j+1,0)         */
        addq    %rbx, %r9                       /* row (i+1,j+1,0)         */
        incq    %rdx
        cmpq    %r13, %rdx
        jb      2b

        incq    %rcx
        cmpq    %r12, %rcx
        jb      1b
        .endm

/* ========================================================================== */
/*                               the exported function                        */
/* ========================================================================== */

        .p2align 4
        .globl  cg
        .type   cg, @function
cg:
        /* rdi = nx, rsi = ny, rdx = nz, rcx = iters,
           r8 = b, r9 = x, 8(%rsp) = work                                    */

        movq    8(%rsp), %r10                   /* work (7th argument)     */

        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $168, %rsp

        /* stack map:
             0(%rsp)  = N            8(%rsp)  = b
            16(%rsp)  = x           24(%rsp)  = r  (= work)
            32(%rsp)  = p           40(%rsp)  = q
            48(%rsp)  = iters       56(%rsp)  = rr
            64(%rsp)  = rr_new      72(%rsp)  = alpha
            80(%rsp)  = beta        96(%rsp)  = 6.0
           112(%rsp)  = scratch mask slot                                 */

        movq    %rdi, %r12                      /* nx                      */
        movq    %rsi, %r13                      /* ny                      */
        movq    %rdx, %r14                      /* nz                      */
        movq    %r8,  8(%rsp)                   /* b                       */
        movq    %r9,  16(%rsp)                  /* x                       */
        movq    %r10, 24(%rsp)                  /* r = work                */
        movq    %rcx, 48(%rsp)                  /* iters                   */

        /* N = nx*ny*nz */
        movq    %rdi, %rax
        imulq   %rsi, %rax
        imulq   %rdx, %rax
        movq    %rax, 0(%rsp)                   /* N                       */

        /* p = work + N, q = work + 2N */
        leaq    (%r10,%rax,8), %r11
        movq    %r11, 32(%rsp)                  /* p                       */
        leaq    (%r11,%rax,8), %r11
        movq    %r11, 40(%rsp)                  /* q                       */

        /* constant 6.0 */
        movabsq $0x4018000000000000, %rdx
        movq    %rdx, 96(%rsp)

        /* ---------------- q = A(x) ---------------- */
        MATVEC  16, 40

        /* ---------------- r = b - A(x) ; p = r ---------------- */
        movq    8(%rsp), %rsi                   /* b                       */
        movq    40(%rsp), %rdx                  /* A(x)                    */
        movq    24(%rsp), %rdi                  /* r                       */
        movq    32(%rsp), %r8                   /* p                       */
        xorq    %rax, %rax
        movq    0(%rsp), %rcx
        .p2align 4
.Linit:
        vmovsd  (%rsi,%rax,8), %xmm0
        vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)            /* r[idx]                  */
        vmovsd  %xmm0, (%r8,%rax,8)             /* p[idx]                  */
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Linit

        /* ---------------- rr = r.r ---------------- */
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rax, %rax
        movq    0(%rsp), %rcx
        .p2align 4
.Ldot1:
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Ldot1
        vmovsd  %xmm0, 56(%rsp)                 /* rr                      */

        /* ==================== CG iterations ==================== */
        .p2align 4
.Liter:
        movq    48(%rsp), %rax
        testq   %rax, %rax
        jle     .Ldone

        /* ------------- q = A(p) ------------- */
        MATVEC  32, 40

        /* ------------- pq = p.q ------------- */
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rax, %rax
        movq    0(%rsp), %rcx
        movq    32(%rsp), %rsi                  /* p                       */
        movq    40(%rsp), %rdx                  /* q                       */
        .p2align 4
.Ldot2:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Ldot2

        /* ------------- alpha = rr / (p.q) ------------- */
        vmovsd  56(%rsp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, 72(%rsp)                 /* alpha                   */

        /* ------------- x += alpha*p ; r -= alpha*q ------------- */
        vmovsd  72(%rsp), %xmm8                 /* alpha                   */
        movq    16(%rsp), %rdi                  /* x                       */
        movq    32(%rsp), %rsi                  /* p                       */
        movq    24(%rsp), %rdx                  /* r                       */
        movq    40(%rsp), %r8                   /* q                       */
        xorq    %rax, %rax
        movq    0(%rsp), %rcx
        .p2align 4
.Lupd1:
        vmovsd  (%rsi,%rax,8), %xmm0            /* p[idx]                  */
        vmulsd  %xmm8, %xmm0, %xmm0             /* alpha*p[idx]            */
        vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)            /* x[idx] += alpha*p[idx]  */

        vmulsd  (%r8,%rax,8), %xmm8, %xmm1      /* alpha*q[idx]            */
        vmovsd  (%rdx,%rax,8), %xmm2            /* r[idx]                  */
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx,%rax,8)            /* r[idx] -= alpha*q[idx]  */

        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lupd1

        /* ------------- rr_new = r.r ------------- */
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rax, %rax
        movq    0(%rsp), %rcx
        .p2align 4
.Ldot3:
        vmovsd  (%rdx,%rax,8), %xmm1
        vmulsd  %xmm1, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Ldot3
        vmovsd  %xmm0, 64(%rsp)                 /* rr_new                  */

        /* ------------- beta = rr_new / rr ------------- */
        vmovsd  56(%rsp), %xmm1                 /* rr                      */
        vdivsd  %xmm1, %xmm0, %xmm2             /* rr_new / rr             */
        vmovsd  %xmm2, 80(%rsp)                 /* beta                    */

        /* ------------- p = r + beta*p ------------- */
        vmovsd  80(%rsp), %xmm8                 /* beta                    */
        movq    32(%rsp), %rdi                  /* p                       */
        movq    24(%rsp), %rsi                  /* r                       */
        xorq    %rax, %rax
        movq    0(%rsp), %rcx
        .p2align 4
.Lupd2:
        vmovsd  (%rdi,%rax,8), %xmm0            /* p[idx]                  */
        vmulsd  %xmm8, %xmm0, %xmm0             /* beta*p[idx]             */
        vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rax,8)            /* p[idx] = r + beta*p     */
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lupd2

        /* ------------- rr = rr_new ; --iters ------------- */
        vmovsd  64(%rsp), %xmm0
        vmovsd  %xmm0, 56(%rsp)
        decq    48(%rsp)
        jmp     .Liter

        /* ==================== return rr ==================== */
        .p2align 4
.Ldone:
        vmovsd  56(%rsp), %xmm0
        vzeroupper
        addq    $168, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
