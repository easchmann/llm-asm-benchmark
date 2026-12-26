/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64:  %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * A and B are n x n x n arrays of doubles stored with the last index
 * fastest:   index(i,j,k) = (i*n + j)*n + k = i*n^2 + j*n + k
 *
 * One time step consists of two half steps
 *      A -> B   (interior points only)
 *      B -> A   (interior points only)
 * where
 *      out(i,j,k) = in(i,j,k)
 *                 + 0.125*(in(i+1,j,k) - 2*in(i,j,k) + in(i-1,j,k))
 *                 + 0.125*(in(i,j+1,k) - 2*in(i,j,k) + in(i,j-1,k))
 *                 + 0.125*(in(i,j,k+1) - 2*in(i,j,k) + in(i,j,k-1))
 *
 * With exact arithmetic this equals
 *      out = 0.125 * (sum of the 6 neighbours + 2*in(i,j,k))
 * which is the form used below (a convex combination of the 7 points,
 * hence numerically very well behaved).
 *
 * The inner loop vectorises over k (4 doubles per ymm register).
 * The structure is
 *      for every half step:            (source base, delta = dst - src)
 *        for i = 1 .. n-2
 *          for j = 1 .. n-2
 *            for k = 1 .. n-2  in steps of 4
 *      and the pointers are advanced purely with additions, so the loop
 *      nests need no division at all.
 *
 *  Registers used:
 *      r15 : base of the current source array (element (0,0,0))
 *      rbx : delta = base(dst) - base(src)   (negated every half step)
 *      r10 : -8*n        r11 : -8*n*n
 *      r12 :  8*n        r13 :  8*n*n
 *      rbp : n-2         rdi : half step counter
 *      rsi : i counter   rax : j counter
 *      rdx : running source pointer (&src[i][j][k])
 *      rcx : chunk counter   r8 : leftover point counter
 *      ymm15 : 0.125 broadcast
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
heat3d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r15
        pushq   %rbp

        /* ---- setup ------------------------------------------------ */
        movq    %rsi, %r12
        shlq    $3, %r12                /* r12 = 8n    (byte stride of j) */
        movq    %rsi, %r13
        imulq   %r12, %r13              /* r13 = 8n^2  (byte stride of i) */

        leaq    -2(%rsi), %rbp          /* rbp = n-2                    */

        movq    %r12, %r10
        negq    %r10                    /* r10 = -8n                    */
        movq    %r13, %r11
        negq    %r11                    /* r11 = -8n^2                  */

        movq    %rdx, %r15              /* source base                  */
        subq    %rdx, %rcx              /* B - A                        */
        movq    %rcx, %rbx              /* delta = dst - src            */

        addq    %rdi, %rdi              /* 2 * tsteps half steps        */
        vbroadcastsd .LC0125(%rip), %ymm15

        .p2align 4
/* ---- one half step: everything reachable from the running pointer ---- */
.Lsubstep:
        leaq    8(%r15,%r13,1), %rdx    /* base + 8n^2 + 8              */
        addq    %r12, %rdx              /* -> src[1][1][1]              */

        movq    %rbp, %rsi              /* i = n-2                      */
.Li:
        movq    %rbp, %rax              /* j = n-2                      */
.Lj:
        movq    %rbp, %rcx
        shrq    $2, %rcx                /* number of 4 point chunks     */
        movq    %rbp, %r8
        andq    $3, %r8                 /* leftover points              */
        testq   %rcx, %rcx
        jz      .Lremchk

        .p2align 4
/* ---------------- vector core: 4 points in k per pass --------------- */
.Lvloop:
        vmovupd  -8(%rdx), %ymm0        /* x[..][k-1 .. k+2]            */
        vmovupd   8(%rdx), %ymm1        /* x[..][k+1 .. k+4]            */
        vaddpd    %ymm1, %ymm0, %ymm0   /* (k-1) + (k+1)                */

        vmovupd  (%rdx,%r13,1), %ymm2   /* (i+1,j,k)                    */
        vmovupd  (%rdx,%r11,1), %ymm3   /* (i-1,j,k)                    */
        vaddpd    %ymm3, %ymm2, %ymm2

        vmovupd  (%rdx,%r12,1), %ymm4   /* (i,j+1,k)                    */
        vmovupd  (%rdx,%r10,1), %ymm5   /* (i,j-1,k)                    */
        vaddpd    %ymm5, %ymm4, %ymm4

        vaddpd    %ymm4, %ymm2, %ymm2
        vaddpd    %ymm2, %ymm0, %ymm0   /* sum of the six neighbours    */

        vmovupd  (%rdx), %ymm6          /* centre                       */
        vaddpd    %ymm6, %ymm6, %ymm6   /* 2 * centre                   */
        vaddpd    %ymm6, %ymm0, %ymm0
        vmulpd    %ymm15, %ymm0, %ymm0  /* * 0.125                      */

        vmovupd  %ymm0, (%rdx,%rbx,1)   /* dst[i][j][k..k+3]            */

        addq     $32, %rdx              /* 4 doubles                    */
        decq     %rcx
        jnz      .Lvloop

/* ---------------- leftover points of the row ------------------------ */
.Lremchk:
        testq   %r8, %r8
        jz      .Lrowdone
        cmpq    $4, %rbp                /* n-2 >= 4  ->  overlap trick  */
        jb      .Lscatail
        /* Redo the last chunk, starting at k = n-5, which also covers the
           remaining k values.  Rewriting already computed points is harmless
           because the result only depends on the source array.            */
        leaq    -32(%rdx,%r8,8), %rdx   /* rdx += 8*rem - 32            */
        movq    $1, %rcx
        xorq    %r8, %r8                /* row is finished afterwards   */
        jmp     .Lvloop

        .p2align 4
/* ---------------- scalar tail (only used when n <= 5) --------------- */
.Lscatail:
.Lsloop:
        vmovsd  -8(%rdx), %xmm0
        vaddsd   8(%rdx), %xmm0, %xmm0
        vmovsd  (%rdx,%r13,1), %xmm1
        vaddsd  (%rdx,%r11,1), %xmm1, %xmm1
        vmovsd  (%rdx,%r12,1), %xmm2
        vaddsd  (%rdx,%r10,1), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rdx), %xmm3
        vaddsd  %xmm3, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rbx,1)
        addq    $8, %rdx
        decq    %r8
        jnz     .Lsloop

/* ---------------- loop nest control --------------------------------- */
.Lrowdone:
        addq    $16, %rdx               /* &src[i][j][n-1] + 2 = &src[i][j+1][1] */
        decq    %rax
        jnz     .Lj

        leaq    (%rdx,%r12,2), %rdx     /* -> &src[i+1][1][1]           */
        decq    %rsi
        jnz     .Li

        addq    %rbx, %r15              /* new source = old destination */
        negq    %rbx                    /* delta = -delta               */
        decq    %rdi
        jnz     .Lsubstep

        vzeroupper
        popq    %rbp
        popq    %r15
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 5
.LC0125:
        .double 0.125
