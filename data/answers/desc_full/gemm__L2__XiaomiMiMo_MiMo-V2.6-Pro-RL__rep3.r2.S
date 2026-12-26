/* ------------------------------------------------------------------
 *  void gemm(long ni, long nj, long nk,
 *            double alpha, double beta,
 *            double *C, const double *A, const double *B)
 *
 *      C := alpha * A * B + beta * C
 *      A : ni x nk   B : nk x nj   C : ni x nj   (row-major doubles)
 *
 * System V AMD64:
 *      rdi = ni, rsi = nj, rdx = nk
 *      xmm0 = alpha, xmm1 = beta
 *      rcx = C, r8 = A, r9 = B
 *
 * Persistent registers:
 *      r12 = rows still to do
 *      r13 = nj
 *      r14 = nk
 *      r15 = &A-Block/C-Block  => r15 = first row of C block
 *      rbx = first row of A block
 *
 * Stack frame (rsp-relative):
 *       0  B base        8  alpha        16 beta
 *      24  cs = 8*nj    32  as = 8*nk
 *      40  rn (1..4)    48  columns left
 *      56  B cursor     64  C cursor     72 scratch
 * ------------------------------------------------------------------ */
        .text
        .globl  gemm
        .type   gemm, @function
        .p2align 4
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $104, %rsp

        movq    %rdi, %r12              /* rows remaining                */
        movq    %rsi, %r13              /* nj                            */
        movq    %rdx, %r14              /* nk                            */
        movq    %rcx, %r15              /* C block base                  */
        movq    %r8,  %rbx              /* A block base                  */
        movq    %r9,   0(%rsp)          /* B base                        */
        movsd   %xmm0, 8(%rsp)          /* alpha                         */
        movsd   %xmm1, 16(%rsp)         /* beta                          */

        movq    %rsi, %rax
        shlq    $3, %rax
        movq    %rax, 24(%rsp)          /* cs = 8*nj                     */
        movq    %rdx, %rax
        shlq    $3, %rax
        movq    %rax, 32(%rsp)          /* as = 8*nk                     */

        .p2align 4
/* ============ row loop : blocks of up to 4 rows =================== */
.Lrowloop:
        testq   %r12, %r12
        jz      .Ldone

        movq    %r12, %rax
        cmpq    $4, %rax
        jbe     .Lrn
        movq    $4, %rax
.Lrn:
        movq    %rax, 40(%rsp)          /* rn = min(4, rows left)        */

        movq    %r13, 48(%rsp)          /* columns left = nj             */
        movq    0(%rsp), %rax
        movq    %rax, 56(%rsp)          /* B cursor = &B[0][0]           */
        movq    %r15, 64(%rsp)          /* C cursor = &C[i][0]           */

        .p2align 4
/* ============ column loop ======================================== */
.Lcollp:
        movq    48(%rsp), %rcx
        testq   %rcx, %rcx
        jz      .Lrowend
        cmpq    $8, %rcx
        jae     .Lblk8
        cmpq    $4, %rcx
        jae     .Lblk4
        jmp     .Ltail

        .p2align 4
/* ================= 8 columns ===================================== */
.Lblk8:
        movq    40(%rsp), %rax          /* rn                            */
        cmpq    $4, %rax
        je      .Lk4x8

        /* ---- rn = 1..3 : 1x8 kernel, one row at a time ---------- */
        movq    %rbx, %rcx              /* &A[i][0]                      */
        movq    64(%rsp), %rdx          /* &C[i][j]                      */
        movq    32(%rsp), %r8           /* as                            */
        movq    24(%rsp), %r9           /* cs                            */
        movq    %rax, 72(%rsp)          /* rows left                     */
        .p2align 4
.Lr1x8:
        movq    56(%rsp), %rsi          /* &B[0][j]  (reset each row)    */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorl    %eax, %eax              /* k = 0                         */
        .p2align 4
.Lk1x8:
        vbroadcastsd (%rcx,%rax,8), %ymm2   /* A[i][k]                  */
        vmovupd  (%rsi), %ymm3               /* B[k][j..j+3]           */
        vmovupd  32(%rsi), %ymm4             /* B[k][j+4..j+7]         */
        vmulpd   %ymm2, %ymm3, %ymm5
        vaddpd   %ymm5, %ymm0, %ymm0
        vmulpd   %ymm2, %ymm4, %ymm5
        vaddpd   %ymm5, %ymm1, %ymm1
        addq    %r9, %rsi                   /* next row of B            */
        incq    %rax
        cmpq    %r14, %rax
        jb      .Lk1x8

        vbroadcastsd  8(%rsp), %ymm2        /* alpha                    */
        vbroadcastsd 16(%rsp), %ymm3        /* beta                     */
        vmulpd   %ymm2, %ymm0, %ymm0
        vmulpd   %ymm2, %ymm1, %ymm1
        vmovupd  (%rdx), %ymm4
        vmovupd  32(%rdx), %ymm5
        vmulpd   %ymm3, %ymm4, %ymm4
        vmulpd   %ymm3, %ymm5, %ymm5
        vaddpd   %ymm4, %ymm0, %ymm0
        vaddpd   %ymm5, %ymm1, %ymm1
        vmovupd  %ymm0, (%rdx)
        vmovupd  %ymm1, 32(%rdx)

        addq    %r8, %rcx                   /* next row of A            */
        addq    %r9, %rdx                   /* next row of C            */
        decq    72(%rsp)
        jnz     .Lr1x8
        jmp     .Ladv8

        .p2align 4
/* ---------------- 4 rows x 8 columns ---------------------------- */
.Lk4x8:
        movq    %rbx, %r8               /* &A[i+0][0]                    */
        movq    32(%rsp), %rax          /* as                            */
        leaq    (%r8,%rax), %r9         /* &A[i+1][0]                    */
        leaq    (%r9,%rax), %r10        /* &A[i+2][0]                    */
        leaq    (%r10,%rax), %r11       /* &A[i+3][0]                    */
        movq    56(%rsp), %rdx          /* &B[0][j]                      */
        movq    24(%rsp), %rcx          /* cs                            */
        xorl    %eax, %eax              /* k = 0                         */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        .p2align 4
.Lk4x8loop:
        vbroadcastsd (%r8,%rax,8),  %ymm8
        vbroadcastsd (%r9,%rax,8),  %ymm9
        vbroadcastsd (%r10,%rax,8), %ymm10
        vbroadcastsd (%r11,%rax,8), %ymm11
        vmovupd  (%rdx), %ymm12
        vmovupd  32(%rdx), %ymm13

        vmulpd   %ymm8, %ymm12, %ymm14
        vaddpd   %ymm14, %ymm0, %ymm0
        vmulpd   %ymm8, %ymm13, %ymm15
        vaddpd   %ymm15, %ymm1, %ymm1
        vmulpd   %ymm9, %ymm12, %ymm14
        vaddpd   %ymm14, %ymm2, %ymm2
        vmulpd   %ymm9, %ymm13, %ymm15
        vaddpd   %ymm15, %ymm3, %ymm3
        vmulpd   %ymm10, %ymm12, %ymm14
        vaddpd   %ymm14, %ymm4, %ymm4
        vmulpd   %ymm10, %ymm13, %ymm15
        vaddpd   %ymm15, %ymm5, %ymm5
        vmulpd   %ymm11, %ymm12, %ymm14
        vaddpd   %ymm14, %ymm6, %ymm6
        vmulpd   %ymm11, %ymm13, %ymm15
        vaddpd   %ymm15, %ymm7, %ymm7

        addq    %rcx, %rdx
        incq    %rax
        cmpq    %r14, %rax
        jb      .Lk4x8loop

        vbroadcastsd  8(%rsp), %ymm8        /* alpha                    */
        vbroadcastsd 16(%rsp), %ymm9        /* beta                     */
        vmulpd   %ymm8, %ymm0, %ymm0
        vmulpd   %ymm8, %ymm1, %ymm1
        vmulpd   %ymm8, %ymm2, %ymm2
        vmulpd   %ymm8, %ymm3, %ymm3
        vmulpd   %ymm8, %ymm4, %ymm4
        vmulpd   %ymm8, %ymm5, %ymm5
        vmulpd   %ymm8, %ymm6, %ymm6
        vmulpd   %ymm8, %ymm7, %ymm7

        movq    64(%rsp), %rdx              /* &C[i][j]                 */
        movq    24(%rsp), %rcx              /* cs                       */

        vmovupd  (%rdx), %ymm10
        vmovupd  32(%rdx), %ymm11
        vmulpd   %ymm9, %ymm10, %ymm10
        vmulpd   %ymm9, %ymm11, %ymm11
        vaddpd   %ymm10, %ymm0, %ymm0
        vaddpd   %ymm11, %ymm1, %ymm1
        vmovupd  %ymm0, (%rdx)
        vmovupd  %ymm1, 32(%rdx)
        addq    %rcx, %rdx

        vmovupd  (%rdx), %ymm10
        vmovupd  32(%rdx), %ymm11
        vmulpd   %ymm9, %ymm10, %ymm10
        vmulpd   %ymm9, %ymm11, %ymm11
        vaddpd   %ymm10, %ymm2, %ymm2
        vaddpd   %ymm11, %ymm3, %ymm3
        vmovupd  %ymm2, (%rdx)
        vmovupd  %ymm3, 32(%rdx)
        addq    %rcx, %rdx

        vmovupd  (%rdx), %ymm10
        vmovupd  32(%rdx), %ymm11
        vmulpd   %ymm9, %ymm10, %ymm10
        vmulpd   %ymm9, %ymm11, %ymm11
        vaddpd   %ymm10, %ymm4, %ymm4
        vaddpd   %ymm11, %ymm5, %ymm5
        vmovupd  %ymm4, (%rdx)
        vmovupd  %ymm5, 32(%rdx)
        addq    %rcx, %rdx

        vmovupd  (%rdx), %ymm10
        vmovupd  32(%rdx), %ymm11
        vmulpd   %ymm9, %ymm10, %ymm10
        vmulpd   %ymm9, %ymm11, %ymm11
        vaddpd   %ymm10, %ymm6, %ymm6
        vaddpd   %ymm11, %ymm7, %ymm7
        vmovupd  %ymm6, (%rdx)
        vmovupd  %ymm7, 32(%rdx)

        .p2align 4
.Ladv8:
        subq    $8, 48(%rsp)                /* columns left -= 8        */
        addq    $64, 56(%rsp)               /* B cursor += 8 columns    */
        addq    $64, 64(%rsp)               /* C cursor += 8 columns    */
        jmp     .Lcollp

        .p2align 4
/* ================= 4 columns ==================================== */
.Lblk4:
        movq    40(%rsp), %rax          /* rn                            */
        cmpq    $4, %rax
        je      .Lk4x4

        /* ---- rn = 1..3 : 1x4 kernel, one row at a time ---------- */
        movq    %rbx, %rcx              /* &A[i][0]                      */
        movq    64(%rsp), %rdx          /* &C[i][j]                      */
        movq    32(%rsp), %r8           /* as                            */
        movq    24(%rsp), %r9           /* cs                            */
        movq    %rax, 72(%rsp)          /* rows left                     */
        .p2align 4
.Lr1x4:
        movq    56(%rsp), %rsi          /* &B[0][j]                      */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
        .p2align 4
.Lk1x4:
        vbroadcastsd (%rcx,%rax,8), %ymm1
        vmovupd  (%rsi), %ymm2
        vmulpd   %ymm1, %ymm2, %ymm3
        vaddpd   %ymm3, %ymm0, %ymm0
        addq    %r9, %rsi
        incq    %rax
        cmpq    %r14, %rax
        jb      .Lk1x4

        vbroadcastsd  8(%rsp), %ymm1        /* alpha                    */
        vbroadcastsd 16(%rsp), %ymm2        /* beta                     */
        vmulpd   %ymm1, %ymm0, %ymm0
        vmovupd  (%rdx), %ymm3
        vmulpd   %ymm2, %ymm3, %ymm3
        vaddpd   %ymm3, %ymm0, %ymm0
        vmovupd  %ymm0, (%rdx)

        addq    %r8, %rcx                   /* next row of A            */
        addq    %r9, %rdx                   /* next row of C  (cs!)     */
        decq    72(%rsp)
        jnz     .Lr1x4
        jmp     .Ladv4

        .p2align 4
/* ---------------- 4 rows x 4 columns ---------------------------- */
.Lk4x4:
        movq    %rbx, %r8
        movq    32(%rsp), %rax              /* as                       */
        leaq    (%r8,%rax), %r9
        leaq    (%r9,%rax), %r10
        leaq    (%r10,%rax), %r11
        movq    56(%rsp), %rdx              /* &B[0][j]                 */
        movq    24(%rsp), %rcx              /* cs                       */
        xorl    %eax, %eax
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        .p2align 4
.Lk4x4loop:
        vbroadcastsd (%r8,%rax,8),  %ymm4
        vbroadcastsd (%r9,%rax,8),  %ymm5
        vbroadcastsd (%r10,%rax,8), %ymm6
        vbroadcastsd (%r11,%rax,8), %ymm7
        vmovupd  (%rdx), %ymm8
        vmulpd   %ymm8, %ymm4, %ymm9
        vaddpd   %ymm9, %ymm0, %ymm0
        vmulpd   %ymm8, %ymm5, %ymm9
        vaddpd   %ymm9, %ymm1, %ymm1
        vmulpd   %ymm8, %ymm6, %ymm9
        vaddpd   %ymm9, %ymm2, %ymm2
        vmulpd   %ymm8, %ymm7, %ymm9
        vaddpd   %ymm9, %ymm3, %ymm3
        addq    %rcx, %rdx
        incq    %rax
        cmpq    %r14, %rax
        jb      .Lk4x4loop

        vbroadcastsd  8(%rsp), %ymm4
        vbroadcastsd 16(%rsp), %ymm5
        vmulpd   %ymm4, %ymm0, %ymm0
        vmulpd   %ymm4, %ymm1, %ymm1
        vmulpd   %ymm4, %ymm2, %ymm2
        vmulpd   %ymm4, %ymm3, %ymm3

        movq    64(%rsp), %rdx
        movq    24(%rsp), %rcx
        vmovupd  (%rdx), %ymm8
        vmulpd   %ymm5, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm0, %ymm0
        vmovupd  %ymm0, (%rdx)
        addq    %rcx, %rdx
        vmovupd  (%rdx), %ymm8
        vmulpd   %ymm5, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm1, %ymm1
        vmovupd  %ymm1, (%rdx)
        addq    %rcx, %rdx
        vmovupd  (%rdx), %ymm8
        vmulpd   %ymm5, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm2, %ymm2
        vmovupd  %ymm2, (%rdx)
        addq    %rcx, %rdx
        vmovupd  (%rdx), %ymm8
        vmulpd   %ymm5, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm3, %ymm3
        vmovupd  %ymm3, (%rdx)

        .p2align 4
.Ladv4:
        subq    $4, 48(%rsp)                /* columns left -= 4        */
        addq    $32, 56(%rsp)
        addq    $32, 64(%rsp)
        jmp     .Lcollp

        .p2align 4
/* ============ 1..3 remaining columns : scalar ==================== */
.Ltail:
        movq    %rbx, %r8               /* &A[i][0]                      */
        movq    64(%rsp), %r10          /* &C[i][j]                      */
        movq    24(%rsp), %rcx          /* cs                            */
        movq    40(%rsp), %rax          /* rn                            */
        movq    %rax, 72(%rsp)          /* rows left                     */
        .p2align 4
.Ltrow:
        movq    56(%rsp), %r9           /* &B[0][j]                      */
        movq    %r10, %r11              /* &C[i][j]                      */
        movq    48(%rsp), %rdx          /* columns left (1..3)           */
        .p2align 4
.Ltcol:
        xorl    %eax, %eax
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r9, %rsi               /* walking pointer over B        */
        .p2align 4
.Ltk:
        movsd   (%r8,%rax,8), %xmm1     /* A[i][k]                       */
        mulsd   (%rsi), %xmm1           /* * B[k][j]                     */
        addsd   %xmm1, %xmm0
        addq    %rcx, %rsi
        incq    %rax
        cmpq    %r14, %rax
        jb      .Ltk

        movsd   (%r11), %xmm1
        mulsd   16(%rsp), %xmm1         /* beta * C                      */
        movsd    8(%rsp), %xmm2
        mulsd   %xmm2, %xmm0            /* alpha * sum                   */
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r11)

        addq    $8, %r9                 /* next column of B              */
        addq    $8, %r11                /* next column of C              */
        decq    %rdx
        jnz     .Ltcol

        addq    %rcx, %r8               /* next row of A                 */
        addq    %rcx, %r10              /* next row of C                 */
        decq    72(%rsp)
        jnz     .Ltrow
        jmp     .Lrowend

        .p2align 4
/* ============ advance to next row block ========================= */
.Lrowend:
        movq    40(%rsp), %rax          /* rn                            */
        subq    %rax, %r12              /* rows left -= rn               */
        movq    32(%rsp), %rdx
        imulq   %rax, %rdx              /* rn * as                       */
        addq    %rdx, %rbx              /* next block of A               */
        movq    24(%rsp), %rdx
        imulq   %rax, %rdx              /* rn * cs                       */
        addq    %rdx, %r15              /* next block of C               */
        jmp     .Lrowloop

.Ldone:
        addq    $104, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
