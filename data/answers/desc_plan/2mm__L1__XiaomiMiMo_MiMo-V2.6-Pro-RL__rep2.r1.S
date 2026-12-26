/*  mm2  --  x86-64 (System V ABI, GNU assembler, AT&T syntax)
 *
 *      tmp = alpha * A * B          A: ni x nk, B: nk x nj, tmp: ni x nj
 *      D   = beta * D + tmp * C     tmp: ni x nj, C: nj x nl, D: ni x nl
 *
 *  Row-major storage; element (r,c) of a matrix with `n` columns is at
 *  index r*n + c.  Columns are traversed with 4-lane AVX blocks; the 0..3
 *  remaining columns per row are handled by a scalar loop, so no array is
 *  ever read or written out of bounds.
 *
 *  Register map:
 *      %rbx ni  %rbp nj  %r12 nk  %r13 nl  %r14 tmp  %r10 B  %r11 C
 *      %ymm6 = alpha in all 4 lanes, %ymm7 = beta in all 4 lanes.
 *      (%xmm6/%xmm7 low lane = alpha/beta for the scalar tails.)
 *      ymm0/ymm1 = accumulators, ymm2/ymm3 = broadcast, ymm4/ymm5 = loads.
 *
 *  NOTE: ymm0/ymm1 accumulate, so they must NOT hold alpha/beta; the
 *  broadcasts are therefore built up front and kept in ymm6/ymm7, which
 *  are never written by the code below.
 */

        .text
        .p2align 4,,15
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* entry stack args: 8(%rsp)=B 16(%rsp)=C 24(%rsp)=D
         * after the six pushes: 56(%rsp)=B 64(%rsp)=C 72(%rsp)=D            */

        movq    %rdi, %rbx                  /* ni                            */
        movq    %rsi, %rbp                  /* nj                            */
        movq    %rdx, %r12                  /* nk                            */
        movq    %rcx, %r13                  /* nl                            */
        movq    %r8,  %r14                  /* tmp                           */
        /* %r9 = A                                                            */
        movq    56(%rsp), %r10              /* B                             */
        movq    64(%rsp), %r11              /* C                             */

        /* alpha / beta in every lane -- built BEFORE ymm0/ymm1 are used      */
        vmovddup        %xmm0, %xmm6        /* [alpha, alpha]                */
        vinsertf128     $1, %xmm6, %ymm6, %ymm6     /* ymm6 = alpha4         */
        vmovddup        %xmm1, %xmm7        /* [beta,  beta ]                */
        vinsertf128     $1, %xmm7, %ymm7, %ymm7     /* ymm7 = beta4          */

/* ------------------------------------------------------------------ */
/*        Stage 1 :  tmp = alpha * A * B                               */
/* ------------------------------------------------------------------ */
        movq    %r9, %r15                   /* A row pointer                 */
        movq    %r14, %rsi                  /* tmp write pointer             */
        movq    %rbx, %rax                  /* row index i                   */

.Lrow1:
        leaq    (,%rbp,8), %rdx             /* 8*nj bytes left in this row   */
        movq    %r10, %r9                   /* B column pointer  (B + 8*j)   */

.Lblk1:                                     /* one 4-column block            */
        cmpq    $32, %rdx
        jb      .Ltail1

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %r15, %rcx                  /* &A[i][k]                      */
        movq    %r9,  %rdi                  /* &B[k][j]                      */
        movq    %r12, %r8                   /* k left                        */
        cmpq    $2, %r8
        jb      .Lodd1
.Lpair1:
        vbroadcastsd    (%rcx), %ymm2       /* A[i][k]                       */
        vmovupd (%rdi), %ymm4               /* B[k][j..j+3]                  */
        vbroadcastsd    8(%rcx), %ymm3      /* A[i][k+1]                     */
        leaq    (%rdi,%rbp,8), %rdi         /* &B[k+1][j]                    */
        vmovupd (%rdi), %ymm5               /* B[k+1][j..j+3]                */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $16, %rcx                   /* two A elements                */
        leaq    (%rdi,%rbp,8), %rdi         /* &B[k+2][j]                    */
        subq    $2, %r8
        cmpq    $2, %r8
        jae     .Lpair1
.Lodd1:
        testq   %r8, %r8
        jz      .Lacc1
        vbroadcastsd    (%rcx), %ymm2       /* A[i][nk-1]                    */
        vmovupd (%rdi), %ymm4               /* B[nk-1][j..j+3]               */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
.Lacc1:
        vaddpd  %ymm1, %ymm0, %ymm0         /* sum over k                    */
        vmulpd  %ymm6, %ymm0, %ymm0         /* * alpha                       */
        vmovupd %ymm0, (%rsi)               /* tmp[i][j..j+3]                */
        addq    $32, %rsi
        addq    $32, %r9                    /* j += 4                        */
        subq    $32, %rdx
        jmp     .Lblk1

.Ltail1:                                    /* 0..3 remaining columns        */
        testq   %rdx, %rdx
        jz      .Lrowend1
.Lcol1:
        vxorpd  %xmm2, %xmm2, %xmm2         /* s = 0                         */
        movq    %r15, %rcx
        movq    %r9,  %rdi
        movq    %r12, %r8
        testq   %r8, %r8
        jz      .Lstore1
.Lkcol1:
        vmovsd  (%rcx), %xmm3               /* A[i][k]                       */
        vmulsd  (%rdi), %xmm3, %xmm3        /* * B[k][j]                     */
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rcx
        leaq    (%rdi,%rbp,8), %rdi         /* + 8*nj : next row of B        */
        subq    $1, %r8
        jnz     .Lkcol1
.Lstore1:
        vmulsd  %xmm6, %xmm2, %xmm2         /* * alpha   (%xmm6 low lane)    */
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        addq    $8, %r9                     /* j += 1                        */
        subq    $8, %rdx
        jnz     .Lcol1
.Lrowend1:
        leaq    (%r15,%r12,8), %r15         /* next A row : + 8*nk           */
        decq    %rax
        jnz     .Lrow1

/* ------------------------------------------------------------------ */
/*        Stage 2 :  D = beta * D + tmp * C                            */
/* ------------------------------------------------------------------ */
        movq    72(%rsp), %rdi              /* D write pointer               */
        movq    %rbx, %rax                  /* row index i                   */
        /* %r14 = tmp row pointer (advances 8*nj per row)                    */

.Lrow2:
        leaq    (,%r13,8), %rsi             /* 8*nl bytes left in D row      */
        movq    %r11, %r10                  /* C column pointer  (C + 8*j)   */

.Lblk2:                                     /* one 4-column block            */
        cmpq    $32, %rsi
        jb      .Ltail2

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %r14, %rcx                  /* &tmp[i][k]                    */
        movq    %r10, %rdx                  /* &C[k][j]                      */
        movq    %rbp, %r8                   /* k left  == nj                 */
        cmpq    $2, %r8
        jb      .Lodd2
.Lpair2:
        vbroadcastsd    (%rcx), %ymm2       /* tmp[i][k]                     */
        vmovupd (%rdx), %ymm4               /* C[k][j..j+3]                  */
        vbroadcastsd    8(%rcx), %ymm3      /* tmp[i][k+1]                   */
        leaq    (%rdx,%r13,8), %rdx         /* &C[k+1][j] : + 8*nl           */
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $16, %rcx
        leaq    (%rdx,%r13,8), %rdx         /* &C[k+2][j]                    */
        subq    $2, %r8
        cmpq    $2, %r8
        jae     .Lpair2
.Lodd2:
        testq   %r8, %r8
        jz      .Lacc2
        vbroadcastsd    (%rcx), %ymm2       /* tmp[i][nj-1]                  */
        vmovupd (%rdx), %ymm4
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
.Lacc2:
        vaddpd  %ymm1, %ymm0, %ymm0         /* sum over k                    */
        vmulpd  (%rdi), %ymm7, %ymm4        /* beta * D[i][j..j+3]           */
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        addq    $32, %r10                   /* j += 4                        */
        subq    $32, %rsi
        jmp     .Lblk2

.Ltail2:                                    /* 0..3 remaining columns        */
        testq   %rsi, %rsi
        jz      .Lrowend2
.Lcol2:
        vxorpd  %xmm2, %xmm2, %xmm2         /* s = 0                         */
        movq    %r14, %rcx
        movq    %r10, %rdx
        movq    %rbp, %r8
        testq   %r8, %r8
        jz      .Lstore2
.Lkcol2:
        vmovsd  (%rcx), %xmm3               /* tmp[i][k]                     */
        vmulsd  (%rdx), %xmm3, %xmm3        /* * C[k][j]                     */
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rcx
        leaq    (%rdx,%r13,8), %rdx         /* + 8*nl : next row of C        */
        subq    $1, %r8
        jnz     .Lkcol2
.Lstore2:
        vmulsd  (%rdi), %xmm7, %xmm3        /* beta * D[i][j]  (%xmm7 lane)  */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdi)
        addq    $8, %rdi
        addq    $8, %r10                    /* j += 1                        */
        subq    $8, %rsi
        jnz     .Lcol2
.Lrowend2:
        leaq    (%r14,%rbp,8), %r14         /* next tmp row : + 8*nj         */
        decq    %rax
        jnz     .Lrow2

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section        .note.GNU-stack,"",@progbits
