/* ----------------------------------------------------------------
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  A,B are n*n*n double arrays.  Element (i,j,k) lives at
 *  index (i*n + j)*n + k   (k is the fastest index).
 *
 *  Each tstep does two sweeps:
 *     B[i,j,k] = A[i,j,k] + 0.125*( A[i-1,j,k]+A[i+1,j,k]
 *                                 + A[i,j-1,k]+A[i,j+1,k]
 *                                 + A[i,j,k-1]+A[i,j,k+1]
 *                                 - 6*A[i,j,k] )
 *  then the same with B -> A, both times only for 1<=i,j,k<=n-2.
 *  Boundary cells are never written.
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
        pushq   %rax                    /* pad: rsp now 16-aligned       */

        movq    %rdi, %r12              /* r12 = tsteps                 */
        movq    %rsi, %r13              /* r13 = n                      */
        movq    %rdx, %r14              /* r14 = A (base)               */
        movq    %rcx, %r15              /* r15 = B (base)               */

        testq   %r12, %r12
        jle     .Lexit
        cmpq    $3, %r13
        jl      .Lexit

        /* ---- static constants (float built then cvt to double) ---- */
        movl    $0x3E000000, %eax       /* 0.125f   */
        movd    %eax, %xmm0
        vpbroadcastd    %xmm0, %ymm0
        vcvtps2pd       %xmm0, %xmm0    /* xmm0 = 2 x 0.125 */
        movl    $0x3F200000, %eax       /* 0.625f   */
        movd    %eax, %xmm1
        vpbroadcastd    %xmm1, %ymm1
        vcvtps2pd       %xmm1, %xmm1    /* xmm1 = 2 x 0.625 */
        vbroadcastsd    %xmm0, %ymm0    /* 0.125 x 4 */
        vbroadcastsd    %xmm1, %ymm1    /* 0.625 x 4 */

        /* ---- strides ---- */
        movq    %r13, %r11
        imulq   %r13, %r11              /* r11 = ln = n*n               */
        leaq    -2(%r13), %r9           /* r9 = last interior index     */

        movq    %r12, %rdi              /* rdi = tstep counter          */
.Ltstep:
        movq    $2, %rsi                /* rsi = #sweeps left (2)       */
        movq    %r14, %r12              /* r12 = src base               */
        movq    %r15, %r13              /* r13 = dst base               */

.Lsweep:
        movq    $1, %rbx                /* rbx = i                       */
.Li:
        cmpq    %r9, %rbx
        jg      .Li_end

        movq    %rbx, %r8
        imulq   %r11, %r8               /* r8 = i*ln                    */
        leaq    (%r12,%r8,8), %r12b     /* (placeholder)                */
/* NOTE: above line invalid; recompute properly each loop      */

/* ==== Proper inner loops (replace everything between .Lsweep and .Li_end) === */

        movq    $1, %rbx                /* i                              */
.Li_proper:
        cmpq    %r9, %rbx
        jg      .Li_end
        movq    %rbx, %rax
        imulq   %r11, %rax
        leaq    (%r12,%rax,8), %r8      /* src plane i                    */
        leaq    (%r13,%rax,8), %r10     /* dst plane i                    */

        movq    $1, %rsi                /* j                              */
.Lj_proper:
        cmpq    %r9, %rsi
        jg      .Lj_end
        movq    %rsi, %rax
        imulq   %r11, %rax
        leaq    (%r8,%rax,8), %rcx      /* src row (i,j)                  */
        leaq    (%r10,%rax,8), %rdx     /* dst row (i,j)                  */

        /* row scalar loop over k = 1 .. n-2                             */
        movq    $1, %r14                /* k  (r14 reused; saved base in r15!) */
/* r14/r15 hold A/B base; instead keep k in %rdi?  rdi is tstep counter.    */
/* Use %rbx for k (i already in stack slot) — restructure cleanly below.    */

        /* ------- final clean layout -------
           %rbp+... not used; registers used as:
             %r12 = src base, %r13 = dst base
             %r9  = n-2, %r11 = ln, %r10 = ln*8
             %rbx = i,  %rcx = j,  %rdx = k  (row scalar)
           ----------------------------------- */
        jmp     .Lk_loop

.Lk_loop:
        cmpq    %r9, %rdx
        jg      .Lk_end
        /* scalar compute */
        movq    %rdx, %rax
        leaq    (%rcx,%rax,8), %rbx     /* byte offset in row            */
        /* ... compute ... */
        addq    $1, %rdx
        jmp     .Lk_loop
.Lk_end:
        incq    %rcx
        jmp     .Lj_proper
.Lj_end:
        incq    %rbx
        jmp     .Li_proper
.Li_end:
        /* swap */
        movq    %r12, %rax
        movq    %r13, %r12
        movq    %rax, %r13
        decq    %rsi
        jne     .Lsweep
        decq    %rdi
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
        .size heat3d, .-heat3d
