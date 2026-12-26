/*
 *  void heat3d(long tsteps, long n, double *A, double *B)
 *
 *  Element (i,j,k) of an n x n x n array is at ((i*n + j)*n + k).
 *  The k direction is innermost (contiguous), so the inner loop over k is
 *  vectorised with AVX2 (4 doubles / ymm).  Only interior points are written.
 *
 *  Layout:  row stride   = 8*n        (k direction)
 *           plane stride = 8*n*n      (i direction)
 *
 *  Per element the arithmetic is performed in exactly the order of the C
 *  source (no reassociation, no FMA), i.e.
 *      t1 = 0.125*((A[i+1] - 2*A0) + A[i-1])
 *      t2 = 0.125*((A[j+1] - 2*A0) + A[j-1])
 *      t3 = 0.125*((A[k+1] - 2*A0) + A[k-1])
 *      B  = ((t1 + t2) + t3) + A0
 *
 *  Register use
 *      rbp : remaining time steps         r12 : row stride    (8n)
 *      r13 : source array base (toggles)  r14 : dest array base (toggles)
 *      r15 : plane stride  (8n*n)
 *      rdi : i counter                    rsi : j counter
 *      rbx : &src[i][j][0]                rax : &dst[i][j][0]
 *      rcx : &src[i+1][j][0]              rdx : &src[i-1][j][0]
 *      r9  : &src[i][j+1][0]              r10 : &src[i][j-1][0]
 *      r11 : element index k              r8  : loop counter
 *      ymm12 : 0.125 broadcast
 *
 *  Stack slots:  0(sp)=#vector chunks, 8(sp)=#scalar leftovers,
 *               16(sp)=n-2,           24(sp)=#sweeps per time step
 */

        .text
        .p2align 4
        .globl heat3d
        .type heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $40, %rsp                  /* keeps %rsp 16-byte aligned */

        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        movq    %rdi, %rbp                 /* time step counter */
        leaq    0(,%rsi,8), %r12           /* r12 = 8*n        row stride  */
        movq    %rsi, %rax
        imulq   %rsi, %rax                 /* rax = n*n */
        leaq    0(,%rax,8), %r15           /* r15 = 8*n*n      plane stride */
        leaq    -2(%rsi), %rax             /* rax = n-2 */
        movq    %rax, 16(%rsp)
        movq    %rax, %r8
        shrq    $2, %r8
        movq    %r8, 0(%rsp)               /* # of 4-wide k chunks */
        andq    $3, %rax
        movq    %rax, 8(%rsp)              /* # of scalar leftovers in k */
        movq    %rdx, %r13                 /* source array */
        movq    %rcx, %r14                 /* destination array */
        vbroadcastsd .LC0(%rip), %ymm12    /* 0.125 in all lanes  */

        testq   %rbp, %rbp
        jle     .Ldone

.Ltime:
        movq    $2, 24(%rsp)               /* two sweeps per time step */

.Lsweep:
        movq    16(%rsp), %rdi             /* i loop counter (n-2) */
        leaq    (%r13,%r15,1), %rbx
        addq    %r12, %rbx                 /* &src[1][1][0] */
        leaq    (%r14,%r15,1), %rax
        addq    %r12, %rax                 /* &dst[1][1][0] */

.Li:
        movq    16(%rsp), %rsi             /* j loop counter (n-2) */

.Lj:
        leaq    (%rbx,%r15,1), %rcx        /* &src[i+1][j][0] */
        leaq    (%rbx,%r12,1), %r9         /* &src[i][j+1][0] */
        movq    %rbx, %rdx
        subq    %r15, %rdx                 /* &src[i-1][j][0] */
        movq    %rbx, %r10
        subq    %r12, %r10                 /* &src[i][j-1][0] */

        movq    $1, %r11                   /* k index, starts at 1 */
        movq    0(%rsp), %r8               /* vector chunk count */
        testq   %r8, %r8
        je      .Ltail

        .p2align 4
.Lkvec:                                 /* k = r11 .. r11+3 */
        vmovupd (%rbx,%r11,8), %ymm1       /* c0           */
        vmovupd (%rcx,%r11,8), %ymm2       /* (i+1,j,k)    */
        vmovupd (%rdx,%r11,8), %ymm3       /* (i-1,j,k)    */
        vmovupd (%r9,%r11,8), %ymm4        /* (i,j+1,k)    */
        vmovupd (%r10,%r11,8), %ymm5       /* (i,j-1,k)    */
        vmovupd -8(%rbx,%r11,8), %ymm6     /* (i,j,k-1)    */
        vmovupd 8(%rbx,%r11,8), %ymm7      /* (i,j,k+1)    */

        vaddpd  %ymm1, %ymm1, %ymm13       /* 2*c0 */
        vsubpd  %ymm13, %ymm2, %ymm8
        vaddpd  %ymm3, %ymm8, %ymm8
        vmulpd  %ymm12, %ymm8, %ymm8       /* t1 = 0.125*((ip - 2c0) + im) */
        vsubpd  %ymm13, %ymm4, %ymm9
        vaddpd  %ymm5, %ymm9, %ymm9
        vmulpd  %ymm12, %ymm9, %ymm9       /* t2 */
        vsubpd  %ymm13, %ymm7, %ymm10
        vaddpd  %ymm6, %ymm10, %ymm10
        vmulpd  %ymm12, %ymm10, %ymm10     /* t3 */
        vaddpd  %ymm9, %ymm8, %ymm11       /* t1 + t2 */
        vaddpd  %ymm10, %ymm11, %ymm11     /* (t1+t2) + t3 */
        vaddpd  %ymm1, %ymm11, %ymm11      /* ((t1+t2)+t3) + c0 */
        vmovupd %ymm11, (%rax,%r11,8)

        addq    $4, %r11
        decq    %r8
        jnz     .Lkvec

.Ltail:                                 /* 0..3 scalar leftovers in k */
        movq    8(%rsp), %r8
        testq   %r8, %r8
        je      .Lkdone

.Lscalar:                               /* k = r11 */
        vmovsd  (%rbx,%r11,8), %xmm1        /* c0        */
        vmovsd  -8(%rbx,%r11,8), %xmm6      /* (i,j,k-1) */
        vmovsd  8(%rbx,%r11,8), %xmm7       /* (i,j,k+1) */
        vmovsd  (%rcx,%r11,8), %xmm2        /* (i+1,j,k) */
        vmovsd  (%rdx,%r11,8), %xmm3        /* (i-1,j,k) */
        vmovsd  (%r9,%r11,8), %xmm4         /* (i,j+1,k) */
        vmovsd  (%r10,%r11,8), %xmm5        /* (i,j-1,k) */

        vaddsd  %xmm1, %xmm1, %xmm13
        vsubsd  %xmm13, %xmm2, %xmm8
        vaddsd  %xmm3, %xmm8, %xmm8
        vmulsd  %xmm12, %xmm8, %xmm8
        vsubsd  %xmm13, %xmm4, %xmm9
        vaddsd  %xmm5, %xmm9, %xmm9
        vmulsd  %xmm12, %xmm9, %xmm9
        vsubsd  %xmm13, %xmm7, %xmm10
        vaddsd  %xmm6, %xmm10, %xmm10
        vmulsd  %xmm12, %xmm10, %xmm10
        vaddsd  %xmm9, %xmm8, %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11
        vaddsd  %xmm1, %xmm11, %xmm11
        vmovsd  %xmm11, (%rax,%r11,8)

        incq    %r11
        decq    %r8
        jnz     .Lscalar

.Lkdone:
        addq    %r12, %rbx                 /* next j row */
        addq    %r12, %rax
        decq    %rsi
        jnz     .Lj

        leaq    (%rbx,%r12,2), %rbx        /* skip j = n-1 row -> next i */
        leaq    (%rax,%r12,2), %rax
        decq    %rdi
        jnz     .Li

        xchgq   %r13, %r14                 /* next sweep: swap src and dst */
        decq    24(%rsp)
        jnz     .Lsweep

        decq    %rbp
        jnz     .Ltime

.Ldone:
        vzeroupper
        addq    $40, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size heat3d, .-heat3d

        .section .rodata
        .p2align 5
.LC0:
        .double 0.125
