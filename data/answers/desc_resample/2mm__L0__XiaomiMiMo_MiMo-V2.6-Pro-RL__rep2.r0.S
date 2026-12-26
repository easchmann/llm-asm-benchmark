/*
 *  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta, double *tmp,
 *           const double *A, const double *B,
 *           const double *C, double *D)
 *
 *      tmp = alpha * A * B      (ni x nj)
 *      D   = beta  * D + tmp*C  (ni x nl)
 *
 *  All matrices are row major.  The two loop nests are evaluated in
 *  i-k-j order: every inner loop therefore walks contiguous memory and
 *  is vectorised with 256 bit AVX arithmetic.  For each element the
 *  floating point operations are performed in exactly the same order as
 *  in the C source, so the results are bit identical.
 *
 *  No library calls are made, only SSE2/AVX/AVX2 instructions are used.
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $120, %rsp

        /* -------------------------------------------------------- */
        /* Spill all arguments into the local frame.                  */
        /*   0(%rsp)  ni        48(%rsp) tmp                         */
        /*   8(%rsp)  nj        56(%rsp) A                           */
        /*  16(%rsp)  nk        64(%rsp) B                           */
        /*  24(%rsp)  nl        72(%rsp) C                           */
        /*  32(%rsp)  alpha     80(%rsp) D                           */
        /*  40(%rsp)  beta      88(%rsp) scratch                     */
        /* The incoming stack arguments B, C, D are at 176/184/192.   */
        /* -------------------------------------------------------- */
        movq    %rdi, 0(%rsp)                 /* ni                 */
        movq    %rsi, 8(%rsp)                 /* nj                 */
        movq    %rdx, 16(%rsp)                /* nk                 */
        movq    %rcx, 24(%rsp)                /* nl                 */
        vmovsd  %xmm0, 32(%rsp)               /* alpha              */
        vmovsd  %xmm1, 40(%rsp)               /* beta               */
        movq    %r8, 48(%rsp)                 /* tmp                */
        movq    %r9, 56(%rsp)                 /* A                  */
        movq    176(%rsp), %rax               /* B                  */
        movq    %rax, 64(%rsp)
        movq    184(%rsp), %rax               /* C                  */
        movq    %rax, 72(%rsp)
        movq    192(%rsp), %rax               /* D                  */
        movq    %rax, 80(%rsp)

        /* ======================================================== */
        /* First loop nest:  tmp = alpha * A * B                     */
        /*   for i { zero tmp row;                                   */
        /*          for k { a = alpha*A[i][k];                       */
        /*                  for j: tmp[i][j] += a * B[k][j] } }     */
        /* ======================================================== */
        movq    0(%rsp),  %rbp                /* i counter (= ni)   */
        movq    8(%rsp),  %r12                /* nj                 */
        movq    16(%rsp), %r13                /* nk                 */
        movq    48(%rsp), %r14                /* tmp row pointer    */
        movq    56(%rsp), %r15                /* A row pointer      */
        movq    64(%rsp), %rbx                /* B base             */
        leaq    0(,%r12,8), %r9               /* nj * 8             */
        leaq    0(,%r13,8), %r10              /* nk * 8             */

.L1_outer:
        testq   %rbp, %rbp
        jz      .L1_done

        /* ----- zero the i-th row of tmp ----- */
        vxorpd  %ymm5, %ymm5, %ymm5
        movq    %r14, %rax
        movq    %r12, %r8
.L1_zero8:
        cmpq    $8, %r8
        jb      .L1_zero4
        vmovupd %ymm5, (%rax)
        vmovupd %ymm5, 32(%rax)
        addq    $64, %rax
        subq    $8, %r8
        jmp     .L1_zero8
.L1_zero4:
        cmpq    $4, %r8
        jb      .L1_zero1
        vmovupd %ymm5, (%rax)
        addq    $32, %rax
        subq    $4, %r8
.L1_zero1:
        testq   %r8, %r8
        jz      .L1_k_init
.L1_zero1_loop:
        vmovsd  %xmm5, (%rax)
        addq    $8, %rax
        decq    %r8
        jnz     .L1_zero1_loop

        /* ----- k loop ----- */
.L1_k_init:
        movq    %r13, %rsi                    /* k counter (= nk)   */
        movq    %r15, %rdx                    /* &A[i][k]           */
        movq    %rbx, %rcx                    /* &B[k][0]           */
.L1_k:
        testq   %rsi, %rsi
        jz      .L1_k_done

        vmovsd  (%rdx), %xmm0                 /* A[i][k]            */
        vmulsd  32(%rsp), %xmm0, %xmm0        /* a = alpha * A[i][k]*/
        vbroadcastsd %xmm0, %ymm0             /* a in all 4 lanes   */

        /* ----- j loop over the row ----- */
        movq    %r12, %r8                     /* j counter (= nj)   */
        movq    %r14, %rax                    /* &tmp[i][j]         */
        movq    %rcx, %rdi                    /* &B[k][j]           */
.L1_v8:
        cmpq    $8, %r8
        jb      .L1_v4
        vmovupd (%rax), %ymm1
        vmovupd 32(%rax), %ymm3
        vmovupd (%rdi), %ymm2
        vmovupd 32(%rdi), %ymm4
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm1, (%rax)
        vmovupd %ymm3, 32(%rax)
        addq    $64, %rax
        addq    $64, %rdi
        subq    $8, %r8
        jmp     .L1_v8
.L1_v4:
        cmpq    $4, %r8
        jb      .L1_s
        vmovupd (%rax), %ymm1
        vmovupd (%rdi), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        addq    $32, %rdi
        subq    $4, %r8
.L1_s:
        testq   %r8, %r8
        jz      .L1_s_done
.L1_s_loop:
        vmovsd  (%rax), %xmm1
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        addq    $8, %rdi
        decq    %r8
        jnz     .L1_s_loop
.L1_s_done:

        addq    $8, %rdx                      /* next A[i][k]       */
        addq    %r9, %rcx                     /* next B row         */
        decq    %rsi
        jmp     .L1_k

.L1_k_done:
        addq    %r9, %r14                     /* next tmp row       */
        addq    %r10, %r15                    /* next A row         */
        decq    %rbp
        jmp     .L1_outer

.L1_done:

        /* ======================================================== */
        /* Second loop nest:  D = beta*D + tmp*C                     */
        /*   for i { for j: D[i][j] *= beta;                        */
        /*          for k { c = tmp[i][k];                          */
        /*                  for j: D[i][j] += c * C[k][j] } }      */
        /* ======================================================== */
        movq    0(%rsp),  %rbp                /* i counter (= ni)   */
        movq    24(%rsp), %r12                /* nl                 */
        movq    8(%rsp),  %r13                /* nj                 */
        movq    80(%rsp), %r14                /* D row pointer      */
        movq    48(%rsp), %r15                /* tmp row pointer    */
        movq    72(%rsp), %rbx                /* C base             */
        leaq    0(,%r12,8), %r9               /* nl * 8             */
        leaq    0(,%r13,8), %r10              /* nj * 8             */
        vmovsd  40(%rsp), %xmm7               /* beta               */
        vbroadcastsd %xmm7, %ymm7

.L2_outer:
        testq   %rbp, %rbp
        jz      .L2_done

        /* ----- D[i][:] *= beta ----- */
        movq    %r12, %r8
        movq    %r14, %rax
.L2_b8:
        cmpq    $8, %r8
        jb      .L2_b4
        vmovupd (%rax), %ymm1
        vmovupd 32(%rax), %ymm2
        vmulpd  %ymm7, %ymm1, %ymm1
        vmulpd  %ymm7, %ymm2, %ymm2
        vmovupd %ymm1, (%rax)
        vmovupd %ymm2, 32(%rax)
        addq    $64, %rax
        subq    $8, %r8
        jmp     .L2_b8
.L2_b4:
        cmpq    $4, %r8
        jb      .L2_b1
        vmovupd (%rax), %ymm1
        vmulpd  %ymm7, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        subq    $4, %r8
.L2_b1:
        testq   %r8, %r8
        jz      .L2_k_init
.L2_b1_loop:
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm7, %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        decq    %r8
        jnz     .L2_b1_loop

        /* ----- k loop ----- */
.L2_k_init:
        movq    %r13, %rsi                    /* k counter (= nj)   */
        movq    %r15, %rdx                    /* &tmp[i][k]         */
        movq    %rbx, %rcx                    /* &C[k][0]           */
.L2_k:
        testq   %rsi, %rsi
        jz      .L2_k_done

        vmovsd  (%rdx), %xmm0                 /* c = tmp[i][k]      */
        vbroadcastsd %xmm0, %ymm0

        movq    %r12, %r8                     /* j counter (= nl)   */
        movq    %r14, %rax                    /* &D[i][j]           */
        movq    %rcx, %rdi                    /* &C[k][j]           */
.L2_v8:
        cmpq    $8, %r8
        jb      .L2_v4
        vmovupd (%rax), %ymm1
        vmovupd 32(%rax), %ymm3
        vmovupd (%rdi), %ymm2
        vmovupd 32(%rdi), %ymm4
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm1, (%rax)
        vmovupd %ymm3, 32(%rax)
        addq    $64, %rax
        addq    $64, %rdi
        subq    $8, %r8
        jmp     .L2_v8
.L2_v4:
        cmpq    $4, %r8
        jb      .L2_s
        vmovupd (%rax), %ymm1
        vmovupd (%rdi), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%rax)
        addq    $32, %rax
        addq    $32, %rdi
        subq    $4, %r8
.L2_s:
        testq   %r8, %r8
        jz      .L2_s_done
.L2_s_loop:
        vmovsd  (%rax), %xmm1
        vmovsd  (%rdi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%rax)
        addq    $8, %rax
        addq    $8, %rdi
        decq    %r8
        jnz     .L2_s_loop
.L2_s_done:

        addq    $8, %rdx                      /* next tmp[i][k]     */
        addq    %r9, %rcx                     /* next C row         */
        decq    %rsi
        jmp     .L2_k

.L2_k_done:
        addq    %r9, %r14                     /* next D row         */
        addq    %r10, %r15                    /* next tmp row       */
        decq    %rbp
        jmp     .L2_outer

.L2_done:

        /* ---------------- epilogue ---------------- */
        addq    $120, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
