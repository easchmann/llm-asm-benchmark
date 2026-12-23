/*
 *  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta,
 *           double *tmp, const double *A, const double *B, const double *C,
 *           double *D);
 *
 *   tmp = alpha * (A * B)                (A: ni x nk, B: nk x nj, tmp: ni x nj)
 *   D   = beta * D + tmp * C             (tmp: ni x nj, C: nj x nl, D: ni x nl)
 *
 *  All matrices are row-major, one element = 8 bytes.  No alignment is assumed.
 *  Uses AVX/AVX2 (256-bit packed doubles, 4 columns per vector) and
 *  vmaskmovpd for the 1..3 element tail block, so no access ever leaves the
 *  arrays (matters on the last row of B/tmp/C/D).
 *  System V AMD64 ABI: ni=rdi, nj=rsi, nk=rdx, nl=rcx, alpha=xmm0, beta=xmm1,
 *  tmp=r8, A=r9, B=8(%rsp), C=16(%rsp), D=24(%rsp).
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        /* ---- prologue: save the 6 callee-saved GPRs (48 bytes) ---- */
        pushq   %r15
        pushq   %r14
        pushq   %r13
        pushq   %r12
        pushq   %rbp
        pushq   %rbx

        /* long-living scalars */
        movq    %rdi, %r12              /* ni */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        movq    %r8,  %rbp              /* tmp base (kept for both stages) */

        /* scalar broadcasts */
        vbroadcastsd %xmm0, %ymm8       /* [alpha x 4] */
        vbroadcastsd %xmm1, %ymm9       /* [beta  x 4] */

        /* tail masks: entry (n & 3) of a 4-lane all-ones/ref zero table */
        leaq    mm2_masks(%rip), %r10
        movq    %r13, %rax
        andq    $3, %rax
        shlq    $5, %rax
        vmovups (%r10,%rax,1), %ymm10   /* mask for nj & 3 lanes */
        movq    %r15, %rax
        andq    $3, %rax
        shlq    $5, %rax
        vmovups (%r10,%rax,1), %ymm11   /* mask for nl & 3 lanes */

        /* =======================================================
         *  Stage A:  tmp = alpha * (A * B)
         *    i : rows of A / tmp
         *    jb: 4 consecutive columns of B / tmp  (byte offset in rdi)
         *    k : dot product over the shared dimension
         * ======================================================= */
        movq    %r9, %rsi               /* rsi = A row base      */
        movq    %rbp, %rbx              /* rbx = tmp row base    */
        movq    56(%rsp), %r11          /* r11 = B               */
        movq    %r12, %rax              /* i counter = ni        */
.LiA:
        xorq    %rdi, %rdi              /* byte offset in the row */
        movq    %r13, %rdx
        shrq    $2, %rdx                /* number of full 4-wide blocks */
        testq   %rdx, %rdx
        jz      .LtA

.LbA:                                   /* one 4-column block of tmp */
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator */
        movq    %rsi, %r8               /* r8 = &A(i,0)            */
        leaq    (%r11,%rdi,1), %r9      /* r9 = &B(0,jb)           */
        movq    %r14, %rcx              /* k counter = nk          */
.LkA:
        vbroadcastsd (%r8), %ymm1              /* A(i,k)          */
        vmulpd  (%r9), %ymm1, %ymm2            /* * B(k,jb..+3)   */
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $8, %r8
        leaq    (%r9,%r13,8), %r9              /* next row of B   */
        decq    %rcx
        jnz     .LkA
        vmulpd  %ymm8, %ymm0, %ymm0            /* * alpha         */
        vmovupd %ymm0, (%rbx,%rdi,1)           /* tmp(i,jb..+3)   */
        addq    $32, %rdi
        decq    %rdx
        jnz     .LbA

.LtA:                                   /* tail: nj & 3 = 1..3 columns */
        movq    %r13, %rcx
        andq    $3, %rcx
        jz      .LnA
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rsi, %r8
        leaq    (%r11,%rdi,1), %r9
        movq    %r14, %rcx
.LkAt:
        vbroadcastsd (%r8), %ymm1
        vmaskmovpd (%r9), %ymm10, %ymm2         /* only valid lanes are read */
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $8, %r8
        leaq    (%r9,%r13,8), %r9
        decq    %rcx
        jnz     .LkAt
        vmulpd  %ymm8, %ymm0, %ymm0
        vmaskmovpd %ymm0, %ymm10, (%rbx,%rdi,1) /* only valid lanes are written */
.LnA:
        leaq    (%rbx,%r13,8), %rbx     /* next row of tmp */
        leaq    (%rsi,%r14,8), %rsi     /* next row of A   */
        decq    %rax
        jnz     .LiA

        /* =======================================================
         *  Stage B:  D = beta*D + tmp * C
         *    i : rows of tmp / D
         *    lb: 4 consecutive columns of C / D  (byte offset in rdi)
         *    j : dot product over the shared dimension
         *  The products are accumulated first (same order as a scalar
         *  reference loop) and beta*D is added at the very end.
         * ======================================================= */
        movq    %rbp, %rsi              /* rsi = tmp row base */
        movq    72(%rsp), %r14          /* r14 = D row base   */
        movq    64(%rsp), %r11          /* r11 = C            */
        movq    %r12, %rax              /* i counter = ni     */
.LiB:
        xorq    %rdi, %rdi
        movq    %r15, %rdx
        shrq    $2, %rdx                /* full 4-wide blocks of D */
        testq   %rdx, %rdx
        jz      .LtB

.LbB:
        vmovupd (%r14,%rdi,1), %ymm4            /* D(i,lb..+3), kept aside */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rsi, %r8                       /* r8 = &tmp(i,0)     */
        leaq    (%r11,%rdi,1), %r9              /* r9 = &C(0,lb)      */
        movq    %r13, %rcx                      /* j counter = nj     */
.LjB:
        vbroadcastsd (%r8), %ymm1              /* tmp(i,j)           */
        vmulpd  (%r9), %ymm1, %ymm2            /* * C(j,lb..+3)      */
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $8, %r8
        leaq    (%r9,%r15,8), %r9              /* next row of C      */
        decq    %rcx
        jnz     .LjB
        vmulpd  %ymm9, %ymm4, %ymm4            /* beta * D           */
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%r14,%rdi,1)           /* D(i,lb..+3)        */
        addq    $32, %rdi
        decq    %rdx
        jnz     .LbB

.LtB:                                   /* tail: nl & 3 = 1..3 columns */
        movq    %r15, %rcx
        andq    $3, %rcx
        jz      .LnB
        vmaskmovpd (%r14,%rdi,1), %ymm11, %ymm4    /* valid D lanes  */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rsi, %r8
        leaq    (%r11,%rdi,1), %r9
        movq    %r13, %rcx
.LjBt:
        vbroadcastsd (%r8), %ymm1
        vmaskmovpd (%r9), %ymm11, %ymm2            /* valid C lanes  */
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $8, %r8
        leaq    (%r9,%r15,8), %r9
        decq    %rcx
        jnz     .LjBt
        vmulpd  %ymm9, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmaskmovpd %ymm0, %ymm11, (%r14,%rdi,1)    /* valid D lanes  */
.LnB:
        leaq    (%rsi,%r13,8), %rsi     /* next row of tmp */
        leaq    (%r14,%r15,8), %r14     /* next row of D   */
        decq    %rax
        jnz     .LiB

        /* ---- epilogue ---- */
        vzeroupper
        popq    %rbx
        popq    %rbp
        popq    %r12
        popq    %r13
        popq    %r14
        popq    %r15
        ret
        .size   mm2, .-mm2

        /* lane masks for the (n & 3)-wide tail block: sign bit of each
         * double element is the mask bit used by vmaskmovpd.            */
        .section .rodata
        .align 32
mm2_masks:
        .quad    0,  0,  0,  0            /* unused (n & 3 == 0) */
        .quad   -1,  0,  0,  0            /* 1 valid lane        */
        .quad   -1, -1,  0,  0            /* 2 valid lanes       */
        .quad   -1, -1, -1,  0            /* 3 valid lanes       */

        .section .note.GNU-stack,"",@progbits
