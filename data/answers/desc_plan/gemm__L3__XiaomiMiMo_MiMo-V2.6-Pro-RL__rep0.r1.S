/*
 * gemm:  C(i,j) = alpha * sum_k A(i,k)*B(k,j) + beta * C(i,j)
 *
 * Arguments (System V AMD64):
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C (ni x nj, row major)
 *   r8  = A (ni x nk, row major)
 *   r9  = B (nk x nj, row major)
 *
 * Algorithm: for each row i of A/C, the row of C is processed in
 * column blocks of 8, 4, 2 and 1 columns.  For a block of w columns
 * the inner loop runs k = 0 .. nk-1 accumulating
 *     acc(w lanes) += A(i,k) * B(k, j0 .. j0+w-1)
 * and afterwards
 *     C(i, j0 .. j0+w-1) = alpha*acc + beta*C(i, j0 .. j0+w-1).
 *
 * Accumulation is done in strictly increasing k with an explicit
 * multiply followed by an add (no FMA), so the rounded result is the
 * same as a naive scalar loop.
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* register marshalling --------------------------------- */
        movq    %r9, %rbx               /* rbx = B base              */
        movq    %r8, %r12               /* r12 = A row base          */
        movq    %rcx, %r14              /* r14 = C row base          */
        movq    %rdi, %r15              /* r15 = row counter (ni)    */
        leaq    (,%rsi,8), %rbp         /* rbp = 8*nj  (B/C stride)  */
        leaq    (,%rdx,8), %r13         /* r13 = 8*nk  (A stride)    */

        /* ymm8 = 4x alpha, ymm9 = 4x beta ---------------------- */
        vmovddup        %xmm0, %xmm8
        vinsertf128     $1, %xmm8, %ymm8, %ymm8
        vmovddup        %xmm1, %xmm9
        vinsertf128     $1, %xmm9, %ymm9, %ymm9
        /* xmm12/xmm13 = scalar alpha/beta for the 1-column tail */
        vmovapd         %xmm0, %xmm12
        vmovapd         %xmm1, %xmm13

        /* =============== outer i loop ========================= */
.Lrow:
        leaq    (%r12,%r13), %rdx       /* rdx = end of A row        */
        movq    %r14, %rcx              /* rcx = C block pointer     */
        movq    %rsi, %r10              /* r10 = columns remaining   */
        movq    %rbx, %r9               /* r9  = B block pointer     */

        /* ---------- 8-column blocks -------------------------- */
.Lj8:
        cmpq    $8, %r10
        jl      .Lj4

        vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 = +0.0               */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 = +0.0               */
        movq    %r12, %r8               /* A walker                  */
        movq    %r9, %r11               /* B walker                  */
.Lk8:
        vbroadcastsd (%r8), %ymm4        /* A(i,k) in all 4 lanes     */
        vmulpd  (%r11), %ymm4, %ymm6     /* B(k,j0..j0+3) * a         */
        vmulpd  32(%r11), %ymm4, %ymm7   /* B(k,j0+4..j0+7) * a       */
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm1, %ymm1
        addq    %rbp, %r11              /* next k row of B           */
        addq    $8, %r8                 /* next k element of A       */
        cmpq    %rdx, %r8
        jne     .Lk8

        vmulpd  %ymm8, %ymm0, %ymm0     /* alpha * acc               */
        vmulpd  %ymm8, %ymm1, %ymm1

        vmovupd (%rcx), %ymm2
        vmulpd  %ymm9, %ymm2, %ymm2     /* beta * C                  */
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)

        vmovupd 32(%rcx), %ymm3
        vmulpd  %ymm9, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm1, 32(%rcx)

        addq    $64, %rcx
        addq    $64, %r9
        subq    $8, %r10
        jmp     .Lj8

        /* ---------- 4-column block --------------------------- */
.Lj4:
        cmpq    $4, %r10
        jl      .Lj2

        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r12, %r8
        movq    %r9, %r11
.Lk4:
        vbroadcastsd (%r8), %ymm4
        vmulpd  (%r11), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0
        addq    %rbp, %r11
        addq    $8, %r8
        cmpq    %rdx, %r8
        jne     .Lk4

        vmulpd  %ymm8, %ymm0, %ymm0
        vmovupd (%rcx), %ymm2
        vmulpd  %ymm9, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)

        addq    $32, %rcx
        addq    $32, %r9
        subq    $4, %r10

        /* ---------- 2-column block (128-bit) ----------------- */
.Lj2:
        cmpq    $2, %r10
        jl      .Lj1

        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r12, %r8
        movq    %r9, %r11
.Lk2:
        vmovddup (%r8), %xmm4            /* A(i,k) in both lanes (m64)*/
        vmulpd  (%r11), %xmm4, %xmm6     /* B(k,j0..j0+1) * a         */
        vaddpd  %xmm6, %xmm0, %xmm0
        addq    %rbp, %r11
        addq    $8, %r8
        cmpq    %rdx, %r8
        jne     .Lk2

        vmulpd  %xmm8, %xmm0, %xmm0      /* xmm8 low = [alpha,alpha]  */
        vmovupd (%rcx), %xmm2
        vmulpd  %xmm9, %xmm2, %xmm2      /* xmm9 low = [beta,beta]    */
        vaddpd  %xmm2, %xmm0, %xmm0
        vmovupd %xmm0, (%rcx)

        addq    $16, %rcx
        addq    $16, %r9
        subq    $2, %r10

        /* ---------- 1-column tail (scalar) ------------------- */
        /* run it exactly when r10 >= 1, i.e. skip only if r10 < 1 */
.Lj1:
        cmpq    $1, %r10
        jl      .Lrow_end

        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r12, %r8
        movq    %r9, %r11
.Lk1:
        vmovsd  (%r8), %xmm4
        vmulsd  (%r11), %xmm4, %xmm6     /* B(k,j0) * a               */
        vaddsd  %xmm6, %xmm0, %xmm0
        addq    %rbp, %r11
        addq    $8, %r8
        cmpq    %rdx, %r8
        jne     .Lk1

        vmulsd  %xmm12, %xmm0, %xmm0     /* alpha * acc               */
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm13, %xmm2, %xmm2     /* beta * C                  */
        vaddsd  %xmm2, %xmm0, %xmm2
        vmovsd  %xmm2, (%rcx)

        /* ---------- next row --------------------------------- */
.Lrow_end:
        addq    %r13, %r12              /* next row of A             */
        addq    %rbp, %r14              /* next row of C             */
        decq    %r15
        jnz     .Lrow

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
