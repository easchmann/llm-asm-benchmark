/*
 *  gemm
 *
 *      void gemm(long ni, long nj, long nk,
 *                double alpha, double beta,
 *                double *C, const double *A, const double *B);
 *
 *      C := alpha * A * B + beta * C
 *
 *      A : ni x nk,  B : nk x nj,  C : ni x nj,  all stored row-major
 *      (element (i,j) of a matrix with c columns lives at index i*c + j).
 *      C is read and written (updated in place); the arrays do not overlap.
 *      ni, nj, nk >= 1.
 *
 *  System V AMD64 ABI:
 *      rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *      rcx = C, r8 = A, r9 = B
 *
 *  Strategy: for each row of C, the columns of the row are processed in
 *  blocks of 16 / 8 / 4 / 2 / 1 consecutive columns.  For one block, the
 *  inner k-loop accumulates  sum_k A[i][k] * B[k][j .. j+W-1]  in vector
 *  registers while streaming along the row of A and along the corresponding
 *  block of rows of B.  The block of C is then updated as
 *
 *      C[i][j..] = alpha * acc + beta * C[i][j..]
 *
 *  Only SSE2 / AVX / AVX2 instructions are used (no AVX-512, no FMA) and no
 *  other function is called.  Every k-sum is accumulated in increasing k
 *  order, exactly as a simple C implementation would do.
 */

        .text

/* ---------------------------------------------------------------------
 *  KERN W, TAG
 *
 *  Process one block of W = 16, 8, 4, 2 or 1 consecutive columns.
 *
 *  In : rax = 8*j  (byte offset of the block inside the row)
 *       r8  = A + i*nk*8          (row of A)
 *       r9  = B base
 *       rcx = C + i*nj*8          (row of C)
 *       r13 = nk (k count),  r15 = 8*nj (row stride of B and C)
 *       ymm/xmm 14 = alpha broadcast,  ymm/xmm 13 = beta broadcast
 *  Out: rdx, rsi, r10, r11 and ymm0..ymm8 are scratch;
 *       rax, r8, r9, rcx, rbx, r12..r15 are preserved.
 * ------------------------------------------------------------------- */
        .macro  KERN W, TAG

        movq    %r8, %r10               /* r10 -> A[i][k]               */
        leaq    (%r9,%rax), %r11        /* r11 -> B[k][j]               */
        leaq    (%rcx,%rax), %rsi       /* rsi -> C[i][j]               */

        /* ---- accumulators : sum_k A[i][k] * B[k][j .. j+W-1] ---- */
        .if \W == 16
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        .endif
        .if \W == 8
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        .endif
        .if \W == 4
        vxorpd  %ymm0, %ymm0, %ymm0
        .endif
        .if \W == 2
        vxorpd  %xmm0, %xmm0, %xmm0
        .endif
        .if \W == 1
        vxorpd  %xmm0, %xmm0, %xmm0
        .endif

        xorq    %rdx, %rdx              /* k = 0                        */
.Lk\TAG:
        .if \W == 16
        vbroadcastsd (%r10), %ymm4
        vmulpd  (%r11), %ymm4, %ymm5
        vmulpd  32(%r11), %ymm4, %ymm6
        vmulpd  64(%r11), %ymm4, %ymm7
        vmulpd  96(%r11), %ymm4, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        .endif
        .if \W == 8
        vbroadcastsd (%r10), %ymm4
        vmulpd  (%r11), %ymm4, %ymm5
        vmulpd  32(%r11), %ymm4, %ymm6
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        .endif
        .if \W == 4
        vbroadcastsd (%r10), %ymm4
        vmulpd  (%r11), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        .endif
        .if \W == 2
        vbroadcastsd (%r10), %ymm4
        vmulpd  (%r11), %xmm4, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        .endif
        .if \W == 1
        vmovsd  (%r10), %xmm4
        vmulsd  (%r11), %xmm4, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        .endif

        addq    $8, %r10                /* next k of the row of A       */
        addq    %r15, %r11              /* next row of this block of B  */
        incq    %rdx
        cmpq    %r13, %rdx
        jb      .Lk\TAG

        /* ---- C[i][j..] = alpha * acc + beta * C[i][j..] ---- */
        .if \W == 16
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm14, %ymm3, %ymm3
        vmovupd (%rsi), %ymm5
        vmovupd 32(%rsi), %ymm6
        vmovupd 64(%rsi), %ymm7
        vmovupd 96(%rsi), %ymm8
        vmulpd  %ymm13, %ymm5, %ymm5
        vmulpd  %ymm13, %ymm6, %ymm6
        vmulpd  %ymm13, %ymm7, %ymm7
        vmulpd  %ymm13, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        vmovupd %ymm0, (%rsi)
        vmovupd %ymm1, 32(%rsi)
        vmovupd %ymm2, 64(%rsi)
        vmovupd %ymm3, 96(%rsi)
        .endif
        .if \W == 8
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm14, %ymm1, %ymm1
        vmovupd (%rsi), %ymm5
        vmovupd 32(%rsi), %ymm6
        vmulpd  %ymm13, %ymm5, %ymm5
        vmulpd  %ymm13, %ymm6, %ymm6
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm1, %ymm1
        vmovupd %ymm0, (%rsi)
        vmovupd %ymm1, 32(%rsi)
        .endif
        .if \W == 4
        vmulpd  %ymm14, %ymm0, %ymm0
        vmovupd (%rsi), %ymm5
        vmulpd  %ymm13, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        .endif
        .if \W == 2
        vmulpd  %xmm14, %xmm0, %xmm0
        vmovupd (%rsi), %xmm5
        vmulpd  %xmm13, %xmm5, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vmovupd %xmm0, (%rsi)
        .endif
        .if \W == 1
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  (%rsi), %xmm5
        vmulsd  %xmm13, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        .endif

        .endm

/* ==================================================================== */
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        andq    $-32, %rsp
        subq    $32, %rsp               /* scratch for alpha / beta      */

        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd (%rsp), %ymm14            /* alpha in all lanes    */
        vbroadcastsd 8(%rsp), %ymm13           /* beta  in all lanes    */

        movq    %rdi, %rbx                      /* rbx  = ni            */
        movq    %rsi, %r15
        shlq    $3, %r15                        /* r15  = 8*nj  (stride)*/
        movq    %rsi, %rax
        andq    $-16, %rax
        shlq    $3, %rax
        movq    %rax, %r12                      /* r12  = 8*(nj & ~15)  */
        movq    %rdx, %r13                      /* r13  = nk            */
        movq    %rdx, %r14
        shlq    $3, %r14                        /* r14  = 8*nk (A stride)*/

        /* rcx = C row pointer, r8 = A row pointer, r9 = B base          */
.Lrow:
        xorq    %rax, %rax                      /* byte offset in row   */

        /* ---- blocks of 16 columns ---- */
.Lj16:
        cmpq    %r12, %rax
        jae     .Lj8
        KERN 16, a16
        addq    $128, %rax
        jmp     .Lj16

        /* ---- remaining columns : 8 / 4 / 2 / 1 ---- */
.Lj8:
        movq    %r15, %rdx
        subq    %rax, %rdx
        cmpq    $64, %rdx
        jb      .Lj4
        KERN 8, a8
        addq    $64, %rax
        jmp     .Lj8
.Lj4:
        movq    %r15, %rdx
        subq    %rax, %rdx
        cmpq    $32, %rdx
        jb      .Lj2
        KERN 4, a4
        addq    $32, %rax
        jmp     .Lj4
.Lj2:
        movq    %r15, %rdx
        subq    %rax, %rdx
        cmpq    $16, %rdx
        jb      .Lj1
        KERN 2, a2
        addq    $16, %rax
        jmp     .Lj2
.Lj1:
        movq    %r15, %rdx
        subq    %rax, %rdx
        cmpq    $8, %rdx
        jb      .Lrow_next
        KERN 1, a1
        addq    $8, %rax
        jmp     .Lj1

.Lrow_next:
        addq    %r14, %r8                       /* next row of A        */
        addq    %r15, %rcx                      /* next row of C        */
        decq    %rbx
        jnz     .Lrow

        vzeroupper
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
