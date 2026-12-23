/*
 * gemm.S — C = alpha*A*B + beta*C   (row-major, in-place update)
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * SysV AMD64 args:  ni=%rdi  nj=%rsi  nk=%rdx  alpha=%xmm0  beta=%xmm1
 *                   C=%rcx   A=%r8    B=%r9
 *
 * For each row of C, walk the row in 32-column blocks (8 ymm accumulators),
 * then 8-column blocks (1 ymm accumulator), then a scalar remainder.  For
 * each block of width W:
 *
 *     acc = beta * C[i][j0 .. j0+W-1]
 *     for k = 0 .. nk-1:
 *         acc += (alpha * A[i][k]) * B[k][j0 .. j0+W-1]
 *     C[i][j0 .. j0+W-1] = acc
 *
 * A ymm register holds 4 doubles, so the 32-column block needs 8 ymm
 * accumulators (ymm0-3, ymm8-11); ymm4 = alpha, ymm5 = beta are kept in
 * registers across the k loop and ymm6/ymm7 are scratch.  AVX1 only
 * (no FMA, no AVX-512).
 */
        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp               /* spill slots for alpha/beta */

        movq    %rsi, %r13              /* r13 = nj                                  */
        movq    %rsi, %rbx
        shlq    $3, %rbx                /* rbx = 8*nj : B row stride in bytes        */
        movq    %rdx, %rbp              /* rbp = nk                                  */
        movq    %r9,  %r12              /* r12 = B base                              */
        movq    %rdi, %r15              /* r15 = rows remaining                      */
        movq    %r8,  %r14              /* r14 = A pointer of the current row        */
                                        /* rcx = current C row+column pointer        */

        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd (%rsp), %ymm4      /* ymm4 = alpha in all lanes                 */
        vbroadcastsd 8(%rsp), %ymm5     /* ymm5 = beta  in all lanes                 */

        testq   %r15, %r15
        je      .Ldone

/* ---------------- row loop -------------------------------------------- */
.Lrow:
        movq    %r12, %r10              /* r10 = B column base for this row          */
        movq    %r13, %r9               /* r9  = columns remaining in this row       */

.Lcol:
        cmpq    $32, %r9
        jge     .Lblk32

.Ltail:
        testq   %r9, %r9                /* columns left in this row?                 */
        jz      .Lrowend
        cmpq    $8, %r9
        jge     .Lblk8

/* ---- scalar remainder: 1..7 columns; one dot product per column ------ */
.Lfin:
        movq    %r14, %rdi              /* rdi walks A row                           */
        movq    %r10, %r11              /* r11 walks B column                        */
        vxorpd  %xmm6, %xmm6, %xmm6     /* acc = 0                                   */
        movq    %rbp, %rdx              /* rdx = k counter                           */
        testq   %rdx, %rdx
        jz      .Ldot
.Lk1:
        vmovsd  (%rdi), %xmm7           /* A[i][k]                                   */
        vmulsd  (%r11), %xmm7, %xmm7    /* * B[k][j]                                 */
        vaddsd  %xmm7, %xmm6, %xmm6
        addq    %rbx, %r11              /* next B row                                */
        addq    $8, %rdi                /* next A[i][k]                              */
        decq    %rdx
        jne     .Lk1
.Ldot:
        vmulsd  %xmm4, %xmm6, %xmm6     /* alpha * dot                               */
        vmovsd  (%rcx), %xmm7
        vmulsd  %xmm5, %xmm7, %xmm7     /* beta * C                                  */
        vaddsd  %xmm7, %xmm6, %xmm6
        vmovsd  %xmm6, (%rcx)
        addq    $8, %rcx                /* next C column                             */
        addq    $8, %r10                /* next B column                             */
        decq    %r9
        jne     .Lfin

/* ---- end of one row --------------------------------------------------- */
.Lrowend:
        leaq    (%r14,%rbp,8), %r14     /* advance A to next row (add nk*8)          */
        decq    %r15
        jne     .Lrow

.Ldone:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

/* ---- 32-column block: 8 ymm accumulators (ymm0-3, ymm8-11) ------------- */
        .p2align 4
.Lblk32:
        movq    %r14, %rdi              /* rdi walks A row                           */
        movq    %r10, %r11              /* r11 walks B rows                          */
        vmovupd   (%rcx), %ymm0         /* acc = beta * C                            */
        vmovupd  32(%rcx), %ymm1
        vmovupd  64(%rcx), %ymm2
        vmovupd  96(%rcx), %ymm3
        vmovupd 128(%rcx), %ymm8
        vmovupd 160(%rcx), %ymm9
        vmovupd 192(%rcx), %ymm10
        vmovupd 224(%rcx), %ymm11
        vmulpd  %ymm5, %ymm0,  %ymm0
        vmulpd  %ymm5, %ymm1,  %ymm1
        vmulpd  %ymm5, %ymm2,  %ymm2
        vmulpd  %ymm5, %ymm3,  %ymm3
        vmulpd  %ymm5, %ymm8,  %ymm8
        vmulpd  %ymm5, %ymm9,  %ymm9
        vmulpd  %ymm5, %ymm10, %ymm10
        vmulpd  %ymm5, %ymm11, %ymm11
        movq    %rbp, %rdx
        testq   %rdx, %rdx
        jz      .Lst32
        .p2align 4
.Lk32:
        vbroadcastsd (%rdi), %ymm6      /* A[i][k]                                   */
        vmulpd  %ymm4, %ymm6, %ymm6     /* * alpha                                   */
        vmovupd   (%r11), %ymm7         /* B[k][j0 .. j0+7]                          */
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0
        vmovupd  32(%r11), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1
        vmovupd  64(%r11), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmovupd  96(%r11), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        vmovupd 128(%r11), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm8, %ymm8
        vmovupd 160(%r11), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm9, %ymm9
        vmovupd 192(%r11), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm10, %ymm10
        vmovupd 224(%r11), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm11, %ymm11
        addq    %rbx, %r11              /* B += next row                             */
        addq    $8, %rdi                /* A: next k                                 */
        decq    %rdx
        jne     .Lk32
.Lst32:
        vmovupd %ymm0,   (%rcx)
        vmovupd %ymm1,  32(%rcx)
        vmovupd %ymm2,  64(%rcx)
        vmovupd %ymm3,  96(%rcx)
        vmovupd %ymm8, 128(%rcx)
        vmovupd %ymm9, 160(%rcx)
        vmovupd %ymm10, 192(%rcx)
        vmovupd %ymm11, 224(%rcx)
        addq    $256, %rcx              /* C row: next 32 columns (32 * 8 bytes)     */
        addq    $256, %r10              /* B: next 32 columns within a B row         */
        subq    $32, %r9
        jmp     .Lcol

/* ---- 8-column block: 1 ymm accumulator -------------------------------- */
        .p2align 4
.Lblk8:
        movq    %r14, %rdi
        movq    %r10, %r11
        vmovupd (%rcx), %ymm0           /* acc = beta * C                            */
        vmulpd  %ymm5, %ymm0, %ymm0
        movq    %rbp, %rdx
        testq   %rdx, %rdx
        jz      .Lst8
        .p2align 4
.Lk8:
        vbroadcastsd (%rdi), %ymm6      /* A[i][k]                                   */
        vmulpd  %ymm4, %ymm6, %ymm6     /* * alpha                                   */
        vmovupd (%r11), %ymm7           /* B[k][j0 .. j0+7]                          */
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0
        addq    %rbx, %r11
        addq    $8, %rdi
        decq    %rdx
        jne     .Lk8
.Lst8:
        vmovupd %ymm0, (%rcx)
        addq    $64, %rcx               /* next 8 C columns (8 * 8 bytes)            */
        addq    $64, %r10
        subq    $8, %r9
        jmp     .Lcol

        .size   gemm, . - gemm
        .section .note.GNU-stack,"",@progbits
