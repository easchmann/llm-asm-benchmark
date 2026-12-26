/* ----------------------------------------------------------------
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  A,B are n*n*n double arrays.  Element (i,j,k) lives at
 *  index (i*n + j)*n + k   (k is the fastest index).
 *
 *  Each iteration does two sweeps:
 *     B[i,j,k] = A[i,j,k] + 0.125*( A[i-1,j,k]+A[i+1,j,k]
 *                                 + A[i,j-1,k]+A[i,j+1,k]
 *                                 + A[i,j,k-1]+A[i,j,k+1]
 *                                 - 6*A[i,j,k] )
 *  then B -> A, both times only for 1<=i,j,k<=n-2.
 *
 *  System V AMD64 ABI:  rdi=tsteps, rsi=n, rdx=A, rcx=B
 * ---------------------------------------------------------------- */
        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        pushq   %rax                    /* keep rsp 16-byte aligned  */

        movq    %rdi, %r12              /* r12 = tsteps               */
        movq    %rsi, %r13              /* r13 = n                    */
        movq    %rdx, %r14              /* r14 = A                    */
        movq    %rcx, %r15              /* r15 = B                    */

        testq   %r12, %r12
        jle     .Lexit
        cmpq    $3, %r13
        jl      .Lexit

        /* -------- constants -------- */
        movl    $0x3E000000, %eax       /* 0.125f                     */
        movd    %eax, %xmm0
        vbroadcastss    %xmm0, %ymm0    /* 8 x 0.125f */
        vcvtps2pd       %xmm0, %xmm0    /* 4 x 0.125  */
        movl    $0x3F200000, %eax       /* 0.625f                     */
        movd    %eax, %xmm1
        vbroadcastss    %xmm1, %ymm1    /* 8 x 0.625f */
        vcvtps2pd       %xmm1, %xmm1    /* 4 x 0.625  */
        vbroadcastsd    %xmm0, %ymm0    /* 4 x 0.125                  */
        vbroadcastsd    %xmm1, %ymm1    /* 4 x 0.625                  */

        /* -------- strides -------- */
        movq    %r13, %r11
        imulq   %r13, %r11              /* r11 = n*n                  */
        leaq    -2(%r13), %rbx          /* rbx = n-2  (last interior) */

        movq    %r12, %rdi              /* rdi = tstep counter        */
.Ltstep:
        movq    $2, %rsi                /* rsi = sweeps remaining     */
.Lsweep:
        /* r14 = src, r15 = dst   (swap after each sweep)             */

        movq    $1, %rax                /* i                          */
.Li:
        cmpq    %rbx, %rax
        jg      .Li_end

        movq    %rax, %r8
        imulq   %r11, %r8               /* r8 = i*n*n                 */
        leaq    (%r14,%r8,8), %r12      /* src plane i                */
        leaq    (%r15,%r8,8), %r13      /* dst plane i                */

        movq    $1, %r10                /* j                          */
.Lj:
        cmpq    %rbx, %r10
        jg      .Lj_end

        movq    %r10, %r8
        imulq   %r13, %r8               /* r8 = j*n    (r13 = n)      */
        addq    %rdx, %r8               /* this is wrong: rdx is A!   */
/* ---- replaced below: use proper registers ---- */

        /* --- we cannot reuse rdx (holds A).  Use memory-free math --- */
        /* Recompute: row offset (i*n + j)*n = (i*n*n) + (j*n)         */
        /* Already have plane offset i*n*n in %r12-%r14?  Recompute.  */

        jmp     .Lj_body

.Lj_body:
        /* --- clean inner computation, recomputing from scratch ---   */
        /* Let r8 = (i*n + j)*n * 8  (byte offset of row start)        */
        movq    %rax, %r8               /* i                          */
        imulq   %r11, %r8               /* i*n*n                      */
        movq    %r10, %rcx              /* j                          */
        imulq   %r13, %rcx              /* j*n                         */
        addq    %rcx, %r8               /* (i*n + j)*n                */
        leaq    (%r14,%r8,8), %r12      /* src row (i,j)              */
        leaq    (%r15,%r8,8), %rcx      /* dst row (i,j)              */

        /* k loop: vectorised, 4 doubles at a time                     */
        movq    $1, %rdx                /* k                          */
.Lk_vec:
        leaq    4(%rdx), %r8
        cmpq    %rbx, %r8               /* if k+4 <= n-2, do 4-wide   */
        jg      .Lk_scalar

        /* cst = *curk*(-2.0) + sum neighbors  (we use 0.125 later)    */
        /* ymm layout: 4 doubles                                         */

        /* load 6 curk values into ymm (8-wide) then blend down to 4    */
        /* Use two xmm loads and blend into one 4-wide xmm              */
        vmovupd (%r12,%rdx,8), %xmm3    /* curk k..k+3                */
        vmovupd 8(%r12,%rdx,8), %xmm4   /* curk k+1..k+4 (extra)      */
        vmovupd -8(%r12,%rdx,8), %xmm2  /* curk k-1..k+2              */

        /* build: prev = curk[k-1..k+2], curk = curk[k..k+3], next = curk[k+1..k+4] */
        /* sum = prev + next   (each 4-wide)                           */
        vaddpd  %xmm2, %xmm4, %xmm5     /* prev + next                */

        /* k-axis: already included above?  NO: prev/next here are k±1 along k */
        /* j-axis neighbors: rows at src row ± n doubles               */
        /* i-axis neighbors: planes at r12 ± n*n doubles                */

        movq    %r11, %r8
        leaq    (%r12,%r8,8), %r9       /* src plane i+1              */
        leaq    (%r12,%r8,8), %r8       /* (reuse)                    */
        negq    %r8
        leaq    (%r12,%r8,8), %r8       /* src plane i-1              */

        movq    %r13, %r8
        leaq    (%r12,%r8,8), %r8       /* src row i, j+1             */
        movq    %r13, %r8
        negq    %r8
        leaq    (%r12,%r8,8), %r8       /* src row i, j-1             */

        /* Actually, we need 6 neighbor sets; let's do it cleanly       */
        /* Re-derive with proper registers each time.                   */

        /* curk: xmm3 = A[i,j,k..k+3]                                  */
        /* allk = A[i,j,k-1..k+2] + A[i,j,k+1..k+4]  = xmm2 + xmm4     */
        /* allj = A[i,j-1,k..k+3] + A[i,j+1,k..k+3]                    */
        /* alli = A[i-1,j,k..k+3] + A[i+1,j,k..k+3]                    */
        /* total = allk + allj + alli                                  */
        /* result = curk*0.625 + total*0.125                           */

        /* Load j neighbors: row at offset (j-1)*n + k, plane i        */
        /*   i.e., from src row (i,j): subtract n doubles for j-1      */
        /*   add n doubles for j+1                                      */
        /* Load i neighbors: subtract n*n doubles for i-1, add n*n     */

        /* All offsets relative to r12 (src row i,j start)             */

        movq    %r13, %r8
        movq    %r11, %r9

        /* j-1 */
        negq    %r8
        leaq    (%r12,%r8,8), %r9       /* wait, need base address     */
        /* OVERWRITING.  Let's use full pointers directly.             */

        /* Recompute pointers:                                         */
        /*   p_self = r12 + k*8                                        */
        /*   p_jprev = r12 - n*8 + k*8                                 */
        /*   p_jnext = r12 + n*8 + k*8                                 */
        /*   p_iprev = r12 - n*n*8 + k*8                               */
        /*   p_inext = r12 + n*n*8 + k*8                               */

        /* Use r8,r9,r12/r13 to hold these, but r12 is being used!     */
        /* Let's use stack or reorganize.  Use xmm loads directly with */
        /* computed effective addresses once we keep base in register. */

        /* r12 = src row (i,j) base  (we will NOT modify it)           */
        /* r13 = dst row (i,j) base                                    */
        /* r11 = n*n,  r10 = j,  rax = i, rdx = k, rbx = n-2           */

        /* Compute base pointers for neighbor rows in scratch regs     */
        /* r8  = r12 + n*8      (j+1)                                  */
        /* r9  = r12 - n*8      (j-1)                                  */
        /* r15 = r12 + n*n*8    (i+1)  -- but r15 is B!  Use stack.     */

        /* Use stack scratch: store computed pointers there.           */

        pushq   %r15                    /* save B temporarily          */
        pushq   %r14                    /* save A temporarily          */

        leaq    (%r12,%r13,8), %r8      /* j+1 row  (r13 = n)          */
        negq    %r13
        leaq    (%r12,%r13,8), %r9      /* j-1 row  (restore r13 after) */
        negq    %r13
        leaq    (%r12,%r11,8), %r15     /* i+1 plane (r11 = n*n)       */
        negq    %r11
        leaq    (%r12,%r11,8), %r14     /* i-1 plane                   */
        negq    %r11

        /* Now: r8=j+1 row, r9=j-1 row, r15=i+1 plane, r14=i-1 plane   */
        /* r13 = n (restored), r11 = n*n (restored)                    */

.Lk_vec2:
        leaq    4(%rdx), %rcx
        cmpq    %rbx, %rcx
        jg      .Lk_scalar2

        /* load curk (k..k+3) from r12 */
        vmovupd (%r12,%rdx,8), %xmm3
        /* load prev/next along k from r12 */
        vmovupd -8(%r12,%rdx,8), %xmm2   /* k-1..k+2 */
        vmovupd  8(%r12,%rdx,8), %xmm4   /* k+1..k+4 */
        vaddpd  %xmm2, %xmm4, %xmm5      /* k-axis sum */

        /* j neighbors: r9 (j-1) and r8 (j+1) */
        movq    %r9, %rcx
        vmovupd (%rcx,%rdx,8), %xmm2     /* j-1 */
        movq    %r8, %rcx
        vmovupd (%rcx,%rdx,8), %xmm4     /* j+1 */
        vaddpd  %xmm2, %xmm4, %xmm6      /* j-axis sum */

        /* i neighbors: r14 (i-1) and r15 (i+1) */
        movq    %r14, %rcx
        vmovupd (%rcx,%rdx,8), %xmm2     /* i-1 */
        movq    %r15, %rcx
        vmovupd (%rcx,%rdx,8), %xmm4     /* i+1 */
        vaddpd  %xmm2, %xmm4, %xmm7      /* i-axis sum */

        vaddpd  %xmm5, %xmm6, %xmm5
        vaddpd  %xmm5, %xmm7, %xmm5      /* total neighbor sum */

        vmulpd  %xmm1, %xmm3, %xmm6      /* curk * 0.625 */
        vmulpd  %xmm0, %xmm5, %xmm2      /* total * 0.125 */
        vaddpd  %xmm2, %xmm6, %xmm6      /* result */

        movq    8(%rsp), %rcx            /* dst row (i,j) base */
        movq    %rcx, %rcx
        vmovupd %xmm6, (%rcx,%rdx,8)

        addq    $4, %rdx
        jmp     .Lk_vec2

.Lk_scalar2:
        cmpq    %rbx, %rdx
        jg      .Lk_done2

        /* single-double scalar step */
        movq    %r12, %rcx
        movsd   (%rcx,%rdx,8), %xmm3    /* curk */
        movsd   -8(%rcx,%rdx,8), %xmm2
        movsd    8(%rcx,%rdx,8), %xmm4
        addsd   %xmm2, %xmm4, %xmm5     /* k-axis sum */

        movq    %r9, %rcx
        movsd   (%rcx,%rdx,8), %xmm2
        movq    %r8, %rcx
        addsd   (%rcx,%rdx,8), %xmm2
        addsd   %xmm2, %xmm5            /* add j-axis */

        movq    %r14, %rcx
        movsd   (%rcx,%rdx,8), %xmm2
        movq    %r15, %rcx
        addsd   (%rcx,%rdx,8), %xmm2
        addsd   %xmm2, %xmm5            /* add i-axis */

        vmulsd  %xmm1, %xmm3, %xmm6     /* curk * 0.625 */
        vmulsd  %xmm0, %xmm5, %xmm2     /* total * 0.125 */
        addsd   %xmm2, %xmm6

        movq    8(%rsp), %rcx            /* dst row */
        movsd   %xmm6, (%rcx,%rdx,8)

        addq    $1, %rdx
        jmp     .Lk_scalar2

.Lk_done2:
        popq    %r14
        popq    %r15

        addq    $1, %r10
        jmp     .Lj

.Lj_end:
        addq    $1, %rax
        jmp     .Li

.Li_end:
        /* swap src and dst */
        movq    %r14, %rax
        movq    %r15, %r14
        movq    %rax, %r15
        subq    $1, %rsi
        jne     .Lsweep

        subq    $1, %rdi
        jg      .Ltstep

.Lexit:
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d
