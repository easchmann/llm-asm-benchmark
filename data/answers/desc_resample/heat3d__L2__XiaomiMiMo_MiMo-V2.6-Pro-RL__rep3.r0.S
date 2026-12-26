/*
 *  heat3d.s  --  x86-64, GNU as (AT&T), System V ABI, AVX2
 *
 *  void heat3d(long tsteps, long n, double *A, double *B);
 *
 *  A, B : n x n x n, element (i,j,k) at (i*n + j)*n + k   (k fastest).
 *
 *  One tstep:
 *      B = A + 0.125*((A[i+1,j,k]-2A+A[i-1,j,k])
 *                   + (A[i,j+1,k]-2A+A[i,j-1,k])
 *                   + (A[i,j,k+1]-2A+A[i,j,k-1]))          (1<=i,j,k<=n-2)
 *      then the identical update from B back into A.
 *
 *  The stencil is rewritten as
 *      B = 0.125*(2*A + S),  S = sum of the six neighbours,
 *  i.e. 5 adds + 1 mul per interior point instead of 3 differences.
 *
 *  Register map (kept for the whole routine):
 *      r12 = n
 *      rbp = sn  = 8*n            rbx = sn2 = 8*n*n
 *      r11 = -sn                  r10 = -sn2
 *      r13 = current source base  r14 = current destination base
 *      r15 = 2*tsteps (number of half updates)
 *      ymm15 = 0.125 broadcast to all four doubles
 *
 *  The work is done as 2*tsteps half updates with the two pointers swapped
 *  after each one.  Each half update visits the interior of the cube in
 *  (i,j,k) tiles (8 x 8 x 32 interior points, i.e. 10 x 10 x 34 doubles of
 *  working set) so that the neighbour planes stay resident in L1/L2, and the
 *  k dimension (contiguous) is done four doubles wide with AVX2.
 *  All loads/stores use unaligned integer/blended forms; no memory operand
 *  is read or written outside the two arrays, and only interior elements of
 *  the destination are ever written.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

.set    BI, 8               /* interior rows  per i tile   */
.set    BJ, 8               /* interior cols  per j tile   */
.set    BK, 32              /* interior elems per k tile   */

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $80, %rsp               /* scratch slots 0..72     */

    movq    %rsi, %r12              /* n                       */
    movq    %rdx, %r13              /* src = A                 */
    movq    %rcx, %r14              /* dst = B                 */

    movq    %rsi, %rbp
    shlq    $3, %rbp                /* sn  = 8*n               */
    movq    %rsi, %rbx
    imulq   %rsi, %rbx
    shlq    $3, %rbx                /* sn2 = 8*n*n             */
    movq    %rbp, %r11
    negq    %r11                    /* -sn                     */
    movq    %rbx, %r10
    negq    %r10                    /* -sn2                    */

    leaq    (%rdi,%rdi,1), %r15     /* r15 = 2*tsteps          */

    vbroadcastsd .LC0(%rip), %ymm15 /* 0.125                   */

/* ------------------------------------------------------------------ */
/*  half update : r13 (src) -> r14 (dst)                              */
/* ------------------------------------------------------------------ */
.Lhalf:
    movq    $1, %rax
    movq    %rax, (%rsp)                     /* ib = 1            */
.Lib:
    movq    %r12, %rax
    decq    %rax                             /* n-1               */
    subq    (%rsp), %rax                     /* n-1-ib            */
    movq    $BI, %rcx
    cmpq    %rcx, %rax
    cmova   %rcx, %rax
    movq    %rax, 8(%rsp)                    /* icount            */

    movq    $1, %rax
    movq    %rax, 16(%rsp)                   /* jb = 1            */
.Ljb:
    movq    %r12, %rax
    decq    %rax
    subq    16(%rsp), %rax                   /* n-1-jb            */
    movq    $BJ, %rcx
    cmpq    %rcx, %rax
    cmova   %rcx, %rax
    movq    %rax, 24(%rsp)                   /* jcount            */

    movq    $1, %rax
    movq    %rax, 32(%rsp)                   /* kb = 1            */
.Lkb:
    movq    %r12, %rax
    decq    %rax
    subq    32(%rsp), %rax                   /* n-1-kb            */
    movq    $BK, %rcx
    cmpq    %rcx, %rax
    cmova   %rcx, %rax
    movq    %rax, 40(%rsp)                   /* kcount            */

    /* &src[ib][jb][kb] , &dst[ib][jb][kb]                               */
    movq    (%rsp), %rax
    imulq   %rbx, %rax                       /* ib*sn2            */
    movq    16(%rsp), %rcx
    imulq   %rbp, %rcx                       /* jb*sn             */
    addq    %rcx, %rax
    movq    32(%rsp), %rcx
    leaq    (%rax,%rcx,8), %rax              /* + 8*kb            */
    leaq    (%r13,%rax), %rdx
    movq    %rdx, 48(%rsp)                   /* srow0             */
    leaq    (%r14,%rax), %rdx
    movq    %rdx, 56(%rsp)                   /* drow0             */

    /* ---------------- i rows inside the i tile ---------------- */
    movq    8(%rsp), %rax
    movq    %rax, 64(%rsp)                   /* i counter         */
.Li:
    movq    48(%rsp), %r8                    /* &src[i][jb][kb]   */
    movq    56(%rsp), %r9                    /* &dst[i][jb][kb]   */
    movq    24(%rsp), %rax
    movq    %rax, 72(%rsp)                   /* j counter         */
.Lj:
    movq    %r8, %rdx
    movq    %r9, %rsi
    movq    40(%rsp), %rax                   /* kcount            */
    movq    %rax, %rcx
    andq    $3, %rcx                         /* scalar remainder  */
    shrq    $2, %rax                         /* vector blocks     */
    jz      .Lk_tail

    .p2align 4
.Lk_vec:
    vmovupd     (%rdx), %ymm0                /* A(k..k+3)         */
    vmovupd     8(%rdx), %ymm1               /* A(k+1..k+4)       */
    vmovupd     -8(%rdx), %ymm2              /* A(k-1..k+2)       */
    vaddpd      %ymm2, %ymm1, %ymm1          /* k neighbours      */
    vmovupd     (%rdx,%rbp,1), %ymm3         /* A(j+1)            */
    vmovupd     (%rdx,%r11,1), %ymm4         /* A(j-1)            */
    vaddpd      %ymm4, %ymm3, %ymm3          /* j neighbours      */
    vmovupd     (%rdx,%rbx,1), %ymm5         /* A(i+1)            */
    vmovupd     (%rdx,%r10,1), %ymm6         /* A(i-1)            */
    vaddpd      %ymm6, %ymm5, %ymm5          /* i neighbours      */
    vaddpd      %ymm3, %ymm1, %ymm7
    vaddpd      %ymm5, %ymm7, %ymm7          /* S = 6 neighbours  */
    vaddpd      %ymm0, %ymm0, %ymm0          /* 2*A               */
    vaddpd      %ymm0, %ymm7, %ymm7          /* 2*A + S           */
    vmulpd      %ymm15, %ymm7, %ymm7         /* * 0.125           */
    vmovupd     %ymm7, (%rsi)
    addq        $32, %rdx
    addq        $32, %rsi
    decq        %rax
    jnz         .Lk_vec

.Lk_tail:
    testq       %rcx, %rcx
    jz          .Lk_done

    .p2align 4
.Lk_scal:
    vmovsd      (%rdx), %xmm0
    vmovsd      8(%rdx), %xmm1
    vmovsd      -8(%rdx), %xmm2
    vaddsd      %xmm2, %xmm1, %xmm1
    vmovsd      (%rdx,%rbp,1), %xmm3
    vmovsd      (%rdx,%r11,1), %xmm4
    vaddsd      %xmm4, %xmm3, %xmm3
    vmovsd      (%rdx,%rbx,1), %xmm5
    vmovsd      (%rdx,%r10,1), %xmm6
    vaddsd      %xmm6, %xmm5, %xmm5
    vaddsd      %xmm3, %xmm1, %xmm7
    vaddsd      %xmm5, %xmm7, %xmm7
    vaddsd      %xmm0, %xmm0, %xmm0
    vaddsd      %xmm0, %xmm7, %xmm7
    vmulsd      %xmm15, %xmm7, %xmm7
    vmovsd      %xmm7, (%rsi)
    addq        $8, %rdx
    addq        $8, %rsi
    decq        %rcx
    jnz         .Lk_scal

.Lk_done:
    /* ---- next row in the j list ---- */
    addq        %rbp, %r8
    addq        %rbp, %r9
    subq        $1, 72(%rsp)
    jnz         .Lj

    /* ---- next i row of the i tile ---- */
    movq        48(%rsp), %rax
    addq        %rbx, %rax
    movq        %rax, 48(%rsp)
    movq        56(%rsp), %rax
    addq        %rbx, %rax
    movq        %rax, 56(%rsp)
    subq        $1, 64(%rsp)
    jnz         .Li

    /* ---- next k tile ---- */
    movq        32(%rsp), %rax
    addq        $BK, %rax
    movq        %rax, 32(%rsp)
    movq        %r12, %rcx
    decq        %rcx
    cmpq        %rcx, %rax
    jb          .Lkb

    /* ---- next j tile ---- */
    movq        16(%rsp), %rax
    addq        $BJ, %rax
    movq        %rax, 16(%rsp)
    movq        %r12, %rcx
    decq        %rcx
    cmpq        %rcx, %rax
    jb          .Ljb

    /* ---- next i tile ---- */
    movq        (%rsp), %rax
    addq        $BI, %rax
    movq        %rax, (%rsp)
    movq        %r12, %rcx
    decq        %rcx
    cmpq        %rcx, %rax
    jb          .Lib

    /* ---- swap src/dst and run the next half update ---- */
    xchg        %r13, %r14
    decq        %r15
    jnz         .Lhalf

    vzeroupper
    addq        $80, %rsp
    popq        %r15
    popq        %r14
    popq        %r13
    popq        %r12
    popq        %rbp
    popq        %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
