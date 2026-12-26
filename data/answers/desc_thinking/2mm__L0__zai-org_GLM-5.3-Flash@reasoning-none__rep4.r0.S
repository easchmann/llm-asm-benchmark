/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Phase 1:  tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
 * Phase 2:  D[i][j] *= beta ; D[i][j] += sum_k tmp[i][k] * C[k][j]
 *
 * All matrices row-major.  Uses AVX (256-bit) with AVX2 register
 * broadcasts.  No AVX-512, no external calls.  System V ABI.
 */

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 4
mm2:
        /* Save callee-saved registers */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Stack-passed args after the six pushes:
           B at 56(%rsp), C at 64(%rsp), D at 72(%rsp).
           %rsp is kept fixed for the whole function. */
        movq    56(%rsp), %rbx          /* %rbx = B                    */
        movq    64(%rsp), %rbp          /* %rbp = C                    */

        movq    %rdi, %r15              /* %r15 = ni                   */
        movq    %rcx, %r14              /* %r14 = nl                   */
        movq    %r9,  %r12              /* %r12 = A                    */
        /* %rsi = nj, %rdx = nk, %r8 = tmp, %xmm0 = alpha, %xmm1 = beta */

        /* =================================================================
           Phase 1: tmp = alpha * A * B
           %r9  row index, %r10 A element pointer, %r11 tmp row base,
           %rax B row pointer, %rcx k counter, %rdi scan pointer,
           %r13 element count, %ymm4 alpha broadcast, %ymm3 t broadcast
           ================================================================= */
        vbroadcastsd %xmm0, %ymm4        /* %ymm4 = alpha (all lanes)   */
        xorl    %r9d, %r9d               /* i = 0                       */

.Lp1_row:
        /* %r10 = A + i*nk , %r11 = tmp + i*nj */
        movq    %r9,  %rax
        imulq   %rdx, %rax
        leaq    (%r12,%rax,8), %r10
        movq    %r9,  %rax
        imulq   %rsi, %rax
        leaq    (%r8,%rax,8), %r11

        /* tmp row := 0 */
        movq    %r11, %rdi
        movq    %rsi, %rax
        vpxor   %xmm2, %xmm2, %xmm2
.Lp1_z4:
        cmpq    $4, %rax
        jb      .Lp1_zt
        vmovupd %ymm2, (%rdi)
        addq    $32, %rdi
        subq    $4, %rax
        jmp     .Lp1_z4
.Lp1_zt:
        testq   %rax, %rax
        je      .Lp1_zd
.Lp1_z1:
        vmovsd  %xmm2, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jne     .Lp1_z1
.Lp1_zd:

        /* tmp row += (alpha * A[i,k]) * B[k,:] */
        movq    %rdx, %rcx               /* k = nk                      */
        movq    %rbx, %rax               /* %rax = B row 0              */
.Lp1_k:
        vmovsd  (%r10), %xmm3            /* a = A[i,k]                  */
        addq    $8, %r10
        vmulsd  %xmm4, %xmm3, %xmm3      /* t = a * alpha               */
        vbroadcastsd %xmm3, %ymm3        /* %ymm3 = t (all lanes)       */

        movq    %r11, %rdi
        movq    %rsi, %r13
.Lp1_a4:
        cmpq    $4, %r13
        jb      .Lp1_at
        vmovupd (%rdi), %ymm0
        vmovupd (%rax), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        addq    $32, %rax
        subq    $4, %r13
        jmp     .Lp1_a4
.Lp1_at:
        testq   %r13, %r13
        je      .Lp1_ad
.Lp1_a1:
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %rax
        decq    %r13
        jne     .Lp1_a1
.Lp1_ad:
        decq    %rcx
        jne     .Lp1_k

        incq    %r9
        cmpq    %r15, %r9
        jb      .Lp1_row

        /* =================================================================
           Phase 2: D = beta * D + tmp * C
           %r13 D row base (moving), %r10 tmp element pointer,
           %rax C row pointer, %rcx k counter, %rdi scan pointer,
           %rdx element count, %ymm4 beta broadcast, %ymm3 t broadcast
           ================================================================= */
        vbroadcastsd %xmm1, %ymm4        /* %ymm4 = beta (all lanes)    */
        movq    72(%rsp), %r13           /* %r13 = D row pointer        */
        xorl    %r9d, %r9d               /* i = 0                       */

.Lp2_row:
        /* %r10 = tmp + i*nj */
        movq    %r9,  %rdi
        imulq   %rsi, %rdi
        leaq    (%r8,%rdi,8), %r10

        /* D row *= beta */
        movq    %r13, %rdi
        movq    %r14, %rdx
.Lp2_b4:
        cmpq    $4, %rdx
        jb      .Lp2_bt
        vmovupd (%rdi), %ymm0
        vmulpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rdx
        jmp     .Lp2_b4
.Lp2_bt:
        testq   %rdx, %rdx
        je      .Lp2_bd
.Lp2_b1:
        vmovsd  (%rdi), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rdx
        jne     .Lp2_b1
.Lp2_bd:

        /* D row += tmp[i,k] * C[k,:] */
        movq    %rsi, %rcx               /* k = nj                      */
        movq    %rbp, %rax               /* %rax = C row 0              */
.Lp2_k:
        vmovsd  (%r10), %xmm3            /* t = tmp[i,k]                */
        addq    $8, %r10
        vbroadcastsd %xmm3, %ymm3        /* %ymm3 = t (all lanes)       */

        movq    %r13, %rdi
        movq    %r14, %rdx
.Lp2_a4:
        cmpq    $4, %rdx
        jb      .Lp2_at
        vmovupd (%rdi), %ymm0
        vmovupd (%rax), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        addq    $32, %rax
        subq    $4, %rdx
        jmp     .Lp2_a4
.Lp2_at:
        testq   %rdx, %rdx
        je      .Lp2_ad
.Lp2_a1:
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        addq    $8, %rax
        decq    %rdx
        jne     .Lp2_a1
.Lp2_ad:
        decq    %rcx
        jne     .Lp2_k

        leaq    (%r13,%r14,8), %r13      /* advance to next D row       */
        incq    %r9
        cmpq    %r15, %r9
        jb      .Lp2_row

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2
