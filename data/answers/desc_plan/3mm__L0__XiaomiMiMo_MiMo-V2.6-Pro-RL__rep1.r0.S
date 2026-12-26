/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * Three chained products, all row-major:
 *
 *   E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * E and F are scratch results (contents unchecked), G is the output.
 * No function is called.  AVX/AVX2 (256 bit, 4 doubles) + SSE2 scalar
 * forms only; every vector access is unaligned.
 *
 * Kernel shape: ACC(M x N) = L(M x K) * R(K x N).  The output column
 * index is the innermost index, so a whole row of R is contiguous and
 * each k-iteration is "acc += scalar * row_of_R" -- 32 columns at a
 * time (8 accumulators of 4 doubles), plus a scalar/vector tail.
 */

        .text
        .globl  mm3
        .type   mm3, @function

/* ----------------------------------------------------------------
   MULMAC(M_MEM, N_MEM, K_MEM, ACC_MEM, L_MEM, R_MEM)
   M_MEM  .. location holding M  (rows of ACC and of L)
   N_MEM  .. location holding N  (columns of ACC and of R)
   K_MEM  .. location holding K  (columns of L, rows of R)
   ACC_MEM ... pointer to ACC (M x N)
   L_MEM  .. pointer to L   (M x K)
   R_MEM  .. pointer to R   (K x N)
   ---------------------------------------------------------------- */
        .macro  MULMAC M_MEM, N_MEM, K_MEM, ACC_MEM, L_MEM, R_MEM

        movq    \M_MEM, %r12              /* M : row counter          */
        movq    \N_MEM, %r14
        shlq    $3, %r14                  /* SN = 8N : byte row stride
                                             of ACC and of R          */
        movq    \K_MEM, %r13              /* K : reduction length     */
        movq    \ACC_MEM, %r15            /* P_ACC                    */
        movq    \L_MEM, %rbx              /* P_L                      */
        movq    \R_MEM, %r11              /* P_R                      */

        testq   %r12, %r12                /* sizes are >= 1, this is  */
        jle     .Lmend\@                  /* just a cheap safety net  */

        movq    %r15, %rax                /* pACC : current ACC row   */
        movq    %rbx, %rcx                /* pL   : current L row     */

.Lrow\@:
        xorl    %edi, %edi                /* b : byte offset of column
                                             block inside the row    */
.Lblock\@:
        leaq    256(%rdi), %r9            /* 32 columns = 256 bytes   */
        cmpq    %r14, %r9
        ja      .Ltail\@                  /* fewer than 32 cols left  */

/* ---------------- full block: 32 columns, 8 ymm accumulators ------- */
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11
        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
        vxorpd  %ymm15, %ymm15, %ymm15

        movq    %rcx, %rsi                /* qL = L row               */
        leaq    (%r11,%rdi), %rdx         /* qR = R row + b           */
        movq    %r13, %r8                 /* k = K                    */
.Lk\@:
        vbroadcastsd (%rsi), %ymm1        /* L scalar, 4 lanes        */

        vmovupd   0(%rdx), %ymm0
        vmulpd    %ymm1, %ymm0, %ymm2
        vaddpd    %ymm2, %ymm8, %ymm8
        vmovupd  32(%rdx), %ymm0
        vmulpd    %ymm1, %ymm0, %ymm2
        vaddpd    %ymm2, %ymm9, %ymm9
        vmovupd  64(%rdx), %ymm0
        vmulpd    %ymm1, %ymm0, %ymm2
        vaddpd    %ymm2, %ymm10, %ymm10
        vmovupd  96(%rdx), %ymm0
        vmulpd    %ymm1, %ymm0, %ymm2
        vaddpd    %ymm2, %ymm11, %ymm11
        vmovupd 128(%rdx), %ymm0
        vmulpd    %ymm1, %ymm0, %ymm2
        vaddpd    %ymm2, %ymm12, %ymm12
        vmovupd 160(%rdx), %ymm0
        vmulpd    %ymm1, %ymm0, %ymm2
        vaddpd    %ymm2, %ymm13, %ymm13
        vmovupd 192(%rdx), %ymm0
        vmulpd    %ymm1, %ymm0, %ymm2
        vaddpd    %ymm2, %ymm14, %ymm14
        vmovupd 224(%rdx), %ymm0
        vmulpd    %ymm1, %ymm0, %ymm2
        vaddpd    %ymm2, %ymm15, %ymm15

        addq    $8, %rsi                  /* next L scalar            */
        addq    %r14, %rdx                /* next R row               */
        decq    %r8
        jnz     .Lk\@

        vmovupd   %ymm8,   0(%rax,%rdi)   /* write the 32 columns     */
        vmovupd   %ymm9,  32(%rax,%rdi)
        vmovupd   %ymm10, 64(%rax,%rdi)
        vmovupd   %ymm11, 96(%rax,%rdi)
        vmovupd   %ymm12,128(%rax,%rdi)
        vmovupd   %ymm13,160(%rax,%rdi)
        vmovupd   %ymm14,192(%rax,%rdi)
        vmovupd   %ymm15,224(%rax,%rdi)

        addq    $256, %rdi                /* next 32-column block     */
        jmp     .Lblock\@

/* ---------------- tail block: columns b .. N-1 --------------------- */
.Ltail\@:
        /* 1. zero the remaining part of the ACC row */
        movq    %rdi, %r10
.Lzvec\@:
        leaq    32(%r10), %r9
        cmpq    %r14, %r9
        ja      .Lzscal\@
        vxorpd  %ymm0, %ymm0, %ymm0
        vmovupd %ymm0, 0(%rax,%r10)
        movq    %r9, %r10
        jmp     .Lzvec\@
.Lzscal\@:
        cmpq    %r14, %r10
        jae     .Lgo\@
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rax,%r10)
        addq    $8, %r10
        jmp     .Lzscal\@

        /* 2. accumulate L[m,k] * R[k, b..N-1] in place, k = 0..K-1 */
.Lgo\@:
        movq    %rcx, %rsi                /* qL = L row               */
        movq    %r11, %rdx                /* qR = R row (column 0)    */
        movq    %r13, %r8                 /* k = K                    */
.Ltk\@:
        vbroadcastsd (%rsi), %ymm1
        movq    %rdi, %r10                /* column offset in the row */
.Ltvec\@:
        leaq    32(%r10), %r9
        cmpq    %r14, %r9
        ja      .Ltscal\@
        vmovupd 0(%rdx,%r10), %ymm0
        vmovupd 0(%rax,%r10), %ymm2
        vmulpd  %ymm1, %ymm0, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, 0(%rax,%r10)
        movq    %r9, %r10
        jmp     .Ltvec\@
.Ltscal\@:
        cmpq    %r14, %r10
        jae     .Ltnext\@
        vmovsd  0(%rdx,%r10), %xmm0       /* last 1..3 columns        */
        vmulsd  %xmm1, %xmm0, %xmm0
        vmovsd  0(%rax,%r10), %xmm2
        vaddsd  %xmm2, %xmm0, %xmm2
        vmovsd  %xmm2, 0(%rax,%r10)
        addq    $8, %r10
        jmp     .Ltscal\@
.Ltnext\@:
        addq    $8, %rsi
        addq    %r14, %rdx
        decq    %r8
        jnz     .Ltk\@

        /* 3. next row of ACC and of L */
        addq    %r14, %rax                /* pACC += 8N               */
        leaq    (%rcx,%r13,8), %rcx       /* pL   += 8K               */
        decq    %r12
        jnz     .Lrow\@

.Lmend\@:
        .endm

/* ---------------------------------------------------------------- */
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp                 /* spill area for the 6
                                             register arguments       */

        movq    %rdi,  0(%rsp)            /* ni */
        movq    %rsi,  8(%rsp)            /* nj */
        movq    %rdx, 16(%rsp)            /* nk */
        movq    %rcx, 24(%rsp)            /* nl */
        movq    %r8,  32(%rsp)            /* nm */
        movq    %r9,  40(%rsp)            /* E  */

        /* E(ni x nj) = A(ni x nk) * B(nk x nj)
           M=ni, N=nj, K=nk, ACC=E, L=A, R=B             */
        MULMAC  0(%rsp), 8(%rsp), 16(%rsp), 40(%rsp), 16(%rbp), 24(%rbp)

        /* F(nj x nl) = C(nj x nm) * D(nm x nl)
           M=nj, N=nl, K=nm, ACC=F, L=C, R=D             */
        MULMAC  8(%rsp), 24(%rsp), 32(%rsp), 32(%rbp), 40(%rbp), 48(%rbp)

        /* G(ni x nl) = E(ni x nj) * F(nj x nl)
           M=ni, N=nl, K=nj, ACC=G, L=E, R=F             */
        MULMAC  0(%rsp), 24(%rsp), 8(%rsp), 56(%rbp), 40(%rsp), 32(%rbp)

        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
