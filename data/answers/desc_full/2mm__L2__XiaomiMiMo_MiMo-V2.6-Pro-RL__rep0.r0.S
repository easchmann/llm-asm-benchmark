/*
 * mm2
 *   void mm2(long ni, long nj, long nk, long nl,
 *            double alpha, double beta,
 *            double *tmp, const double *A, const double *B,
 *            const double *C, double *D);
 *
 *   Computes   D = alpha * A * B * C + beta * D
 *
 *   A  : ni x nk    (row major)
 *   B  : nk x nj    (row major)
 *   C  : nj x nl    (row major)
 *   D  : ni x nl    (row major, input / output)
 *   tmp: ni x nj    (scratch, holds alpha*(A*B))
 *
 *   The work is done in two rank-1-update driven stages, both inner
 *   loops streaming contiguous memory:
 *
 *     stage 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
 *     stage 2:  D[i][l]   = sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
 *
 *   Only SSE2 is used (available on every x86-64 CPU); the packed
 *   double loops process 4 elements at a time (2 x 128-bit).
 *
 *   Register allocation (System V):
 *     rdi=ni rsi=nj rdx=nk rcx=nl
 *     xmm0=alpha xmm1=beta
 *     r8=tmp r9=A  16(%rbp)=B 24(%rbp)=C 32(%rbp)=D
 */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp               /* -48(%rbp) keeps nl */

        /* ---- save / distribute the arguments ---- */
        movq    %rdi, %r15              /* ni */
        movq    %rsi, %r14              /* nj */
        movq    %rdx, %r13              /* nk */
        movq    %rcx, -48(%rbp)         /* nl (stack scratch) */
        movq    %r8,  %rbx              /* tmp base */
        /* %r9  = A base */

        movaps  %xmm0, %xmm8
        unpcklpd %xmm8, %xmm8           /* (alpha, alpha) */
        movaps  %xmm1, %xmm9
        unpcklpd %xmm9, %xmm9           /* (beta,  beta)  */

        /* =====================================================
           Stage 1 :  tmp (ni x nj) = alpha * (A * B)

           r15 = ni        r14 = nj        r13 = nk
           r11 = nj*8      r8  = B         r9  = A         rbx = tmp
           r10 = i         r12 = k         rdx = A-row     rsi = B-row
           rdi = tmp-row   rax/rcx = inner loop counters
           ===================================================== */
        movq    16(%rbp), %r8           /* B base */
        leaq    (,%r14,8), %r11         /* byte stride of nj doubles */

        movq    %rbx, %rdi              /* tRow = tmp */
        movq    %r9,  %rdx              /* aRow = A   */
        xorl    %r10d, %r10d            /* i = 0 */
        jmp     .L1_test

.L1_row:
        /* --- zero the tmp row (nj doubles) --- */
        xorl    %eax, %eax
        movq    %r14, %rcx
        andq    $-4, %rcx
        pxor    %xmm5, %xmm5
        testq   %rcx, %rcx
        jz      .L1_zerorest
.L1_zero4:
        movupd  %xmm5, (%rdi,%rax,8)
        movupd  %xmm5, 16(%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .L1_zero4
.L1_zerorest:
        cmpq    %r14, %rax
        jge     .L1_kinit
.L1_zero1:
        movq    $0, (%rdi,%rax,8)
        incq    %rax
        cmpq    %r14, %rax
        jb      .L1_zero1

        /* --- k loop: tmp[i][j] += (alpha*A[i][k]) * B[k][j] --- */
.L1_kinit:
        movq    %r8, %rsi               /* bRow = B */
        xorl    %r12d, %r12d            /* k = 0 */
        jmp     .L1_ktest
.L1_k:
        movsd   (%rdx,%r12,8), %xmm0    /* A[i][k] */
        mulsd   %xmm8, %xmm0            /* * alpha */
        unpcklpd %xmm0, %xmm0           /* broadcast */

        xorl    %eax, %eax
        movq    %r14, %rcx
        andq    $-4, %rcx
        testq   %rcx, %rcx
        jz      .L1_tail
.L1_j4:
        movupd  (%rsi,%rax,8), %xmm1
        movupd  16(%rsi,%rax,8), %xmm2
        mulpd   %xmm0, %xmm1
        mulpd   %xmm0, %xmm2
        movupd  (%rdi,%rax,8), %xmm3
        movupd  16(%rdi,%rax,8), %xmm4
        addpd   %xmm1, %xmm3
        addpd   %xmm2, %xmm4
        movupd  %xmm3, (%rdi,%rax,8)
        movupd  %xmm4, 16(%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .L1_j4
.L1_tail:
        movq    %r14, %rcx
        subq    %rax, %rcx
        cmpq    $2, %rcx
        jb      .L1_one
        movupd  (%rsi,%rax,8), %xmm1
        mulpd   %xmm0, %xmm1
        movupd  (%rdi,%rax,8), %xmm3
        addpd   %xmm1, %xmm3
        movupd  %xmm3, (%rdi,%rax,8)
        addq    $2, %rax
.L1_one:
        cmpq    %r14, %rax
        jge     .L1_knext
        movsd   (%rsi,%rax,8), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   (%rdi,%rax,8), %xmm3
        addsd   %xmm1, %xmm3
        movsd   %xmm3, (%rdi,%rax,8)
.L1_knext:
        addq    %r11, %rsi              /* bRow += nj*8 */
        incq    %r12
.L1_ktest:
        cmpq    %r13, %r12
        jb      .L1_k

        /* --- next row --- */
        addq    %r11, %rdi              /* tRow += nj*8 */
        leaq    (,%r13,8), %rax         /* nk*8 */
        addq    %rax, %rdx              /* aRow += nk*8 */
        incq    %r10
.L1_test:
        cmpq    %r15, %r10
        jb      .L1_row

        /* =====================================================
           Stage 2 :  D (ni x nl) = tmp * C + beta * D

           r12 = nl        r11 = nl*8      r8 = C    r9 = D
           r10 = i         r13 = tRow      rdi = D-row
           rsi = C-row     rdx = j         rax/rcx = inner loop
           ===================================================== */
        movq    -48(%rbp), %r12         /* nl */
        movq    24(%rbp), %r8           /* C base */
        movq    32(%rbp), %r9           /* D base */
        leaq    (,%r12,8), %r11         /* byte stride of nl doubles */

        movq    %rbx, %r13              /* tRow = tmp */
        movq    %r9,  %rdi              /* dRow = D   */
        xorl    %r10d, %r10d            /* i = 0 */
        jmp     .L2_test

.L2_row:
        /* --- D[i][l] *= beta --- */
        xorl    %eax, %eax
        movq    %r12, %rcx
        andq    $-4, %rcx
        testq   %rcx, %rcx
        jz      .L2_betarest
.L2_beta4:
        movupd  (%rdi,%rax,8), %xmm1
        movupd  16(%rdi,%rax,8), %xmm2
        mulpd   %xmm9, %xmm1
        mulpd   %xmm9, %xmm2
        movupd  %xmm1, (%rdi,%rax,8)
        movupd  %xmm2, 16(%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .L2_beta4
.L2_betarest:
        cmpq    %r12, %rax
        jge     .L2_jinit
.L2_beta1:
        movsd   (%rdi,%rax,8), %xmm1
        mulsd   %xmm9, %xmm1
        movsd   %xmm1, (%rdi,%rax,8)
        incq    %rax
        cmpq    %r12, %rax
        jb      .L2_beta1

        /* --- j loop: D[i][l] += tmp[i][j] * C[j][l] --- */
.L2_jinit:
        movq    %r8, %rsi               /* cRow = C */
        xorl    %edx, %edx              /* j = 0 */
        jmp     .L2_jtest
.L2_j:
        movsd   (%r13,%rdx,8), %xmm0    /* tmp[i][j] */
        unpcklpd %xmm0, %xmm0           /* broadcast */

        xorl    %eax, %eax
        movq    %r12, %rcx
        andq    $-4, %rcx
        testq   %rcx, %rcx
        jz      .L2_tail
.L2_l4:
        movupd  (%rsi,%rax,8), %xmm1
        movupd  16(%rsi,%rax,8), %xmm2
        mulpd   %xmm0, %xmm1
        mulpd   %xmm0, %xmm2
        movupd  (%rdi,%rax,8), %xmm3
        movupd  16(%rdi,%rax,8), %xmm4
        addpd   %xmm1, %xmm3
        addpd   %xmm2, %xmm4
        movupd  %xmm3, (%rdi,%rax,8)
        movupd  %xmm4, 16(%rdi,%rax,8)
        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .L2_l4
.L2_tail:
        movq    %r12, %rcx
        subq    %rax, %rcx
        cmpq    $2, %rcx
        jb      .L2_one
        movupd  (%rsi,%rax,8), %xmm1
        mulpd   %xmm0, %xmm1
        movupd  (%rdi,%rax,8), %xmm3
        addpd   %xmm1, %xmm3
        movupd  %xmm3, (%rdi,%rax,8)
        addq    $2, %rax
.L2_one:
        cmpq    %r12, %rax
        jge     .L2_jnext
        movsd   (%rsi,%rax,8), %xmm1
        mulsd   %xmm0, %xmm1
        movsd   (%rdi,%rax,8), %xmm3
        addsd   %xmm1, %xmm3
        movsd   %xmm3, (%rdi,%rax,8)
.L2_jnext:
        addq    %r11, %rsi              /* cRow += nl*8 */
        incq    %rdx
.L2_jtest:
        cmpq    %r14, %rdx
        jb      .L2_j

        /* --- next row --- */
        addq    %r11, %rdi              /* dRow += nl*8 */
        leaq    (,%r14,8), %rax         /* nj*8 */
        addq    %rax, %r13              /* tRow += nj*8 */
        incq    %r10
.L2_test:
        cmpq    %r15, %r10
        jb      .L2_row

        /* ---- epilogue ---- */
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
