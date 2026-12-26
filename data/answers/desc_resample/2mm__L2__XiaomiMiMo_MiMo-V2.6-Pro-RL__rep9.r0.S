/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   D = alpha * A * B * C + beta * D
 *
 *   A   : ni x nk,  B : nk x nj,  C : nj x nl,  D : ni x nl   (row-major)
 *   tmp : ni x nj scratch space  (holds alpha*A*B on return)
 *
 * Calls:      none
 * Vector ISA: SSE2 / AVX / AVX2 (no AVX-512, no FMA)
 *
 * System V AMD64 register usage on entry:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8 = tmp,  r9 = A,  8(rsp) = B,  16(rsp) = C,  24(rsp) = D
 *
 * Algorithm (all inner loops are contiguous, so they vectorise well):
 *   1) tmp = 0
 *   2) for i, k:  a = alpha*A[i,k];  tmp[i,0..nj) += a * B[k,0..nj)
 *      -> tmp = alpha * (A*B)
 *   3) D *= beta
 *   4) for i, j:  D[i,0..nl) += tmp[i,j] * C[j,0..nl)
 */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* after the 6 pushes the stack arguments are at
           56(rsp)=B, 64(rsp)=C, 72(rsp)=D */

        /* persistent values */
        movq    %rdi, %rbx              /* ni  */
        movq    %rsi, %rbp              /* nj  */
        movq    %rdx, %r12              /* nk  */
        movq    %rcx, %r13              /* nl  */
        movq    %r8,  %r14              /* tmp */
        movq    %r9,  %r15              /* A   */

        /* constants in every processor: ymm6 = alpha, ymm7 = beta */
        vbroadcastsd %xmm0, %ymm6
        vbroadcastsd %xmm1, %ymm7

        /* ----------------------------------------------------------------
           1) zero the ni*nj elements of tmp
           ---------------------------------------------------------------- */
        movq    %rbx, %rax
        imulq   %rbp, %rax              /* rax = ni*nj            */
        movq    %r14, %r9               /* r9  = tmp              */
        vpxor   %ymm0, %ymm0, %ymm0     /* 0.0                    */
        cmpq    $4, %rax
        jl      .Lz_tail
.Lz_vec:
        vmovupd %ymm0, (%r9)
        addq    $32, %r9
        subq    $4, %rax
        cmpq    $4, %rax
        jge     .Lz_vec
.Lz_tail:
        testq   %rax, %rax
        jz      .Lz_done
.Lz_sclr:
        vmovsd  %xmm0, (%r9)
        addq    $8, %r9
        decq    %rax
        jne     .Lz_sclr
.Lz_done:

        /* ----------------------------------------------------------------
           2) tmp = alpha * A * B        (i over rows, k over contraction)
           ---------------------------------------------------------------- */
        movq    56(%rsp), %r8           /* B                      */
        movq    %r14, %rsi              /* &tmp[i,0]  (row ptr)   */
        movq    %r15, %rdx              /* &A[i,k]    (row ptr)   */
        movq    %rbx, %rdi              /* i = ni                 */
.Li1:
        movq    %r12, %rcx              /* k = nk                 */
.Lk1:
        vbroadcastsd (%rdx), %ymm0      /* A[i,k] in all 4 lanes  */
        vmulpd  %ymm6, %ymm0, %ymm0     /* a = alpha * A[i,k]     */

        movq    %rsi, %r9               /* &tmp[i,0]              */
        movq    %r8,  %r11              /* &B[k,0]                */
        movq    %rbp, %r10              /* j = nj                 */

        cmpq    $8, %r10
        jl      .Lj1_vec_test
.Lj1_unr:                               /* 8 doubles per step     */
        vmovupd (%r11),       %ymm1
        vmovupd 32(%r11),     %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  (%r9),   %ymm1, %ymm1
        vaddpd  32(%r9), %ymm2, %ymm2
        vmovupd %ymm1, (%r9)
        vmovupd %ymm2, 32(%r9)
        addq    $64, %r11
        addq    $64, %r9
        subq    $8, %r10
        cmpq    $8, %r10
        jge     .Lj1_unr
.Lj1_vec_test:
        cmpq    $4, %r10
        jl      .Lj1_tail
.Lj1_vec:                               /* 4 doubles per step     */
        vmovupd (%r11), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%r9),  %ymm1, %ymm1
        vmovupd %ymm1, (%r9)
        addq    $32, %r11
        addq    $32, %r9
        subq    $4, %r10
        cmpq    $4, %r10
        jge     .Lj1_vec
.Lj1_tail:
        testq   %r10, %r10
        jz      .Lj1_done
.Lj1_sclr:                              /* tail: 1..3 elements    */
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r9),  %xmm1, %xmm1
        vmovsd  %xmm1, (%r9)
        addq    $8, %r11
        addq    $8, %r9
        decq    %r10
        jne     .Lj1_sclr
.Lj1_done:

        addq    $8, %rdx                /* next column of A       */
        leaq    (%r8,%rbp,8), %r8       /* next row of B          */
        decq    %rcx
        jne     .Lk1

        leaq    (%rsi,%rbp,8), %rsi     /* next row of tmp        */
        decq    %rdi
        jne     .Li1

        /* ----------------------------------------------------------------
           3) D = beta * D
           ---------------------------------------------------------------- */
        movq    72(%rsp), %r8           /* D                      */
        movq    %rbx, %rax
        imulq   %r13, %rax              /* rax = ni*nl            */
        movq    %r8, %r9
        cmpq    $4, %rax
        jl      .Ld_tail
.Ld_vec:
        vmovupd (%r9), %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        addq    $32, %r9
        subq    $4, %rax
        cmpq    $4, %rax
        jge     .Ld_vec
.Ld_tail:
        testq   %rax, %rax
        jz      .Ld_done
.Ld_sclr:
        vmovsd  (%r9), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %r9
        decq    %rax
        jne     .Ld_sclr
.Ld_done:

        /* ----------------------------------------------------------------
           4) D += tmp * C
           ---------------------------------------------------------------- */
        movq    64(%rsp), %r11          /* C                      */
        movq    %r14, %rdx              /* &tmp[i,j]  (running)   */
        movq    %r8,  %rsi              /* &D[i,0]    (row ptr)   */
        movq    %rbx, %rdi              /* i = ni                 */
.Li2:
        movq    %r11, %rcx              /* &C[j,0] restarts/row   */
        movq    %rbp, %rax              /* j = nj                 */
.Lj2:
        vbroadcastsd (%rdx), %ymm5      /* t = tmp[i,j]           */
        addq    $8, %rdx

        movq    %rsi, %r9               /* &D[i,0]                */
        movq    %r13, %r10              /* l = nl                 */

        cmpq    $8, %r10
        jl      .Ll2_vec_test
.Ll2_unr:                               /* 8 doubles per step     */
        vmovupd (%rcx),       %ymm0
        vmovupd 32(%rcx),     %ymm1
        vmulpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm1, %ymm1
        vaddpd  (%r9),   %ymm0, %ymm0
        vaddpd  32(%r9), %ymm1, %ymm1
        vmovupd %ymm0, (%r9)
        vmovupd %ymm1, 32(%r9)
        addq    $64, %rcx
        addq    $64, %r9
        subq    $8, %r10
        cmpq    $8, %r10
        jge     .Ll2_unr
.Ll2_vec_test:
        cmpq    $4, %r10
        jl      .Ll2_tail
.Ll2_vec:                               /* 4 doubles per step     */
        vmovupd (%rcx), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vaddpd  (%r9),  %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        addq    $32, %rcx
        addq    $32, %r9
        subq    $4, %r10
        cmpq    $4, %r10
        jge     .Ll2_vec
.Ll2_tail:
        testq   %r10, %r10
        jz      .Ll2_done
.Ll2_sclr:                              /* tail: 1..3 elements    */
        vmovsd  (%rcx), %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vaddsd  (%r9),  %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        addq    $8, %rcx
        addq    $8, %r9
        decq    %r10
        jne     .Ll2_sclr
.Ll2_done:

        decq    %rax
        jne     .Lj2

        leaq    (%rsi,%r13,8), %rsi     /* next row of D          */
        decq    %rdi
        jne     .Li2

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
