/* -----------------------------------------------------------------
 *  void gemm(long ni, long nj, long nk,
 *            double alpha, double beta,
 *            double *C, const double *A, const double *B)
 *
 *    C = alpha * A * B + beta * C
 *    A : ni x nk,  B : nk x nj,  C : ni x nj   (all row-major doubles)
 *
 * System V AMD64:
 *    rdi = ni, rsi = nj, rdx = nk
 *    xmm0 = alpha, xmm1 = beta
 *    rcx = C, r8 = A, r9 = B
 *
 * Registers kept for the whole function:
 *    r12 = rows remaining
 *    r13 = nj
 *    r14 = nk
 *    r15 = &C[i][0]   (first row of the current row block)
 *    rbx = &A[i][0]   (first row of the current row block)
 *
 * Stack (rsp-relative):
 *     0  B            8  alpha       16 beta
 *    24  cs = 8*nj    32 as = 8*nk
 *    40  rn (1..4)    48 columns left
 *    56  B cursor     64 C cursor    72 scratch
 *
 * Rows are processed in blocks of 4, columns in blocks of 4 with a
 * scalar dot product for the remaining 1..3 columns.
 * ----------------------------------------------------------------- */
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

        /* ---- split the arguments ---- */
        movq    %rdi, %r12              /* r12 = rows remaining          */
        movq    %rsi, %r13              /* r13 = nj                      */
        movq    %rdx, %r14              /* r14 = nk                      */
        movq    %rcx, %r15              /* r15 = &C[i][0]                */
        movq    %r8,  %rbx              /* rbx = &A[i][0]                */
        movq    %r9,   0(%rsp)          /* B                             */
        movsd   %xmm0, 8(%rsp)          /* alpha                         */
        movsd   %xmm1, 16(%rsp)         /* beta                          */

        movq    %rsi, %rax
        shlq    $3, %rax
        movq    %rax, 24(%rsp)          /* cs = 8*nj  (row step of B,C)  */
        movq    %rdx, %rax
        shlq    $3, %rax
        movq    %rax, 32(%rsp)          /* as = 8*nk  (row step of A)    */

        .p2align 4
/* ================== row blocks of up to 4 rows ==================== */
.Lrowloop:
        testq   %r12, %r12
        jz      .Ldone

        movq    %r12, %rax
        cmpq    $4, %rax
        jbe     .Lrnset
        movq    $4, %rax
.Lrnset:
        movq    %rax, 40(%rsp)          /* rn = min(4, rows left)        */

        movq    %r13, 48(%rsp)          /* columns left = nj             */
        movq    0(%rsp), %rax
        movq    %rax, 56(%rsp)          /* B cursor  = &B[0][0]          */
        movq    %r15, 64(%rsp)          /* C cursor  = &C[i][0]          */

        .p2align 4
/* ======================== column blocks =========================== */
.Lcollp:
        movq    48(%rsp), %rcx          /* columns left                  */
        testq   %rcx, %rcx
        jz      .Lrowend
        cmpq    $4, %rcx
        jb      .Ltails                 /* 1..3 columns -> scalar tail    */

        /* ------------------- 4 columns ------------------- */
        movq    40(%rsp), %rax          /* rn                           */
        cmpq    $4, %rax
        je      .Lk4x4

        /* rn = 1..3 : the 1x4 kernel, one row at a time                */
        movq    %rbx, %r8               /* &A[i][0]                     */
        movq    64(%rsp), %r10          /* &C[i][j]                     */
        movq    24(%rsp), %rcx          /* cs                           */
        movq    32(%rsp), %rdx          /* as                           */
        movq    %rax, 72(%rsp)          /* row counter                  */
        .p2align 4
.Lr1x4:
        movq    56(%rsp), %r9           /* &B[0][j] (reset per row)     */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax              /* k = 0                        */
        .p2align 4
.Lk1x4:
        vbroadcastsd (%r8,%rax,8), %ymm1    /* A[i][k]                  */
        vmovupd  (%r9), %ymm2               /* B[k][j..j+3]             */
        vmulpd   %ymm1, %ymm2, %ymm2
        vaddpd   %ymm2, %ymm0, %ymm0
        addq    %rcx, %r9                   /* next row of B            */
        incq    %rax
        cmpq    %r14, %rax
        jb      .Lk1x4

        /* C = alpha * acc + beta * C                                  */
        vbroadcastsd  8(%rsp), %ymm1        /* alpha                    */
        vbroadcastsd 16(%rsp), %ymm2        /* beta                     */
        vmulpd   %ymm1, %ymm0, %ymm0
        vmovupd  (%r10), %ymm3
        vmulpd   %ymm2, %ymm3, %ymm3
        vaddpd   %ymm3, %ymm0, %ymm0
        vmovupd  %ymm0, (%r10)

        addq    %rdx, %r8                   /* next row of A            */
        addq    %rcx, %r10                  /* next row of C            */
        decq    72(%rsp)
        jnz     .Lr1x4
        jmp     .Ladv4

        .p2align 4
/* ------------- 4 rows x 4 columns ------------------------------- */
.Lk4x4:
        movq    %rbx, %r8               /* &A[i+0][0]                   */
        movq    %r14, %rax
        leaq    (%r8,%rax,8), %r9       /* &A[i+1][0]                   */
        leaq    (%r9,%rax,8), %r10      /* &A[i+2][0]                   */
        leaq    (%r10,%rax,8), %r11     /* &A[i+3][0]                   */
        movq    56(%rsp), %rdx          /* &B[0][j]                     */
        movq    24(%rsp), %rcx          /* cs                           */
        xorl    %eax, %eax              /* k = 0                        */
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
        vmovupd  (%rdx), %ymm8              /* B[k][j..j+3]             */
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

        /* C = alpha * acc + beta * C                                  */
        vbroadcastsd  8(%rsp), %ymm4        /* alpha                    */
        vbroadcastsd 16(%rsp), %ymm5        /* beta                     */
        vmulpd   %ymm4, %ymm0, %ymm0
        vmulpd   %ymm4, %ymm1, %ymm1
        vmulpd   %ymm4, %ymm2, %ymm2
        vmulpd   %ymm4, %ymm3, %ymm3

        movq    64(%rsp), %rdx              /* &C[i][j]                 */
        movq    24(%rsp), %rcx              /* cs                       */
        /* row 0 */
        vmovupd  (%rdx), %ymm8
        vmulpd   %ymm5, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm0, %ymm0
        vmovupd  %ymm0, (%rdx)
        addq    %rcx, %rdx
        /* row 1 */
        vmovupd  (%rdx), %ymm8
        vmulpd   %ymm5, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm1, %ymm1
        vmovupd  %ymm1, (%rdx)
        addq    %rcx, %rdx
        /* row 2 */
        vmovupd  (%rdx), %ymm8
        vmulpd   %ymm5, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm2, %ymm2
        vmovupd  %ymm2, (%rdx)
        addq    %rcx, %rdx
        /* row 3 */
        vmovupd  (%rdx), %ymm8
        vmulpd   %ymm5, %ymm8, %ymm8
        vaddpd   %ymm8, %ymm3, %ymm3
        vmovupd  %ymm3, (%rdx)
        jmp     .Ladv4

        .p2align 4
.Ladv4:
        subq    $4, 48(%rsp)                /* columns left -= 4        */
        addq    $32, 56(%rsp)               /* B cursor += 4 columns    */
        addq    $32, 64(%rsp)               /* C cursor += 4 columns    */
        jmp     .Lcollp

        .p2align 4
/* ---------------- 1..3 remaining columns : scalar ---------------- */
.Ltails:
        movq    %rbx, %r8               /* &A[i][0]                     */
        movq    64(%rsp), %r10          /* &C[i][j]                     */
        movq    24(%rsp), %rcx          /* cs                           */
        movq    40(%rsp), %rax          /* rn                           */
        movq    %rax, 72(%rsp)          /* row counter                  */
        .p2align 4
.Ltrow:
        movq    56(%rsp), %r9           /* &B[0][j]                     */
        movq    %r10, %r11              /* &C[i][j]                     */
        movq    48(%rsp), %rdx          /* columns left (1..3)          */
        .p2align 4
.Ltcol:
        xorl    %eax, %eax              /* k = 0                        */
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r9, %rsi               /* walking pointer over B       */
        .p2align 4
.Ltk:
        movsd   (%r8,%rax,8), %xmm1     /* A[i][k]                      */
        mulsd   (%rsi), %xmm1           /* * B[k][j]                    */
        addsd   %xmm1, %xmm0
        addq    %rcx, %rsi
        incq    %rax
        cmpq    %r14, %rax
        jb      .Ltk

        /* C[i][j] = alpha*sum + beta*C[i][j]                          */
        movsd   (%r11), %xmm1
        mulsd   16(%rsp), %xmm1            /* beta * C                 */
        movsd    8(%rsp), %xmm2            /* alpha                    */
        mulsd   %xmm2, %xmm0               /* alpha * sum              */
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r11)

        addq    $8, %r9                    /* next column of B         */
        addq    $8, %r11                   /* next column of C         */
        decq    %rdx
        jnz     .Ltcol

        addq    %rcx, %r8                  /* next row of A            */
        addq    %rcx, %r10                 /* next row of C            */
        decq    72(%rsp)
        jnz     .Ltrow
        jmp     .Lrowend

        .p2align 4
/* =================== advance to the next row block ================ */
.Lrowend:
        movq    40(%rsp), %rax          /* rn                           */
        subq    %rax, %r12              /* rows left -= rn              */
        movq    32(%rsp), %rdx
        imulq   %rax, %rdx              /* rn * as                      */
        addq    %rdx, %rbx              /* A -> next block              */
        movq    24(%rsp), %rdx
        imulq   %rax, %rdx              /* rn * cs                      */
        addq    %rdx, %r15              /* C -> next block              */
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
