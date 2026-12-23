/* ====================================================================
 * gemm --  C := alpha * A * B + beta * C
 *
 *   void gemm(long ni, long nj, long nk,
 *             double alpha, double beta,
 *             double *C, const double *A, const double *B);
 *
 *   A : ni x nk   B : nk x nj   C : ni x nj   all stored row-major
 *   (elem (i,j) of a c-column matrix is at index i*c + j).
 *
 *   System V AMD64 ABI, GNU assembler / AT&T syntax, x86-64 Linux.
 *   SSE2 + AVX only, no calls to anything, no AVX-512.
 * ==================================================================== */

        .text
        .p2align 4,,15
        .globl  gemm
        .type   gemm, @function
gemm:
        /* Arguments:
         *   ni = %rdi   nj = %rsi   nk = %rdx
         *   alpha = %xmm0   beta = %xmm1
         *   C = %rcx    A = %r8     B = %r9
         */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp                 /* scratch, keeps %rsp 16-aligned */

        leaq    (,%rdx,8), %r12           /* r12 = t = 8*nk  (A row stride)  */
        leaq    (,%rsi,8), %r13           /* r13 = s = 8*nj  (B,C row stride)*/

        vmovsd  %xmm0, (%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd (%rsp), %ymm14       /* alpha in all 4 lanes           */
        vbroadcastsd 8(%rsp), %ymm15      /* beta  in all 4 lanes           */

        movq    %rcx, %r15                /* r15 = &C[i0][0]                */
        /* live for the whole function:
         *   %r8  = &A[i0][0]   %r9 = &B[0][0]   %r15 = &C[i0][0]
         *   %r12 = 8*nk        %r13 = 8*nj      %rdi = rows left
         *   %ymm14 = alpha     %ymm15 = beta */

        cmpq    $4, %rdi
        jl      .Lleftrows

/* ===================== blocks of four rows of C ===================== */
.Lrowblk:                                 /* rows i0 .. i0+3                */
        xorl    %ebx, %ebx                /* rbx = J = j*8                  */
        movq    %r13, %rbp
        shrq    $5, %rbp                  /* rbp = nj/4 blocks of 4 columns */
        testq   %rbp, %rbp
        jz      .Ltail

/* ---------- 4 x 4 micro kernel (inner product over k) -------------- */
.Ljblk:
        movq    %r8, %rax                 /* &A[i0][k]                      */
        leaq    (%r8,%r12), %r10          /* &A[i0+1][k] = %rax + t         */
        leaq    (%r9,%rbx), %rcx          /* &B[0][j]                       */
        movq    %r12, %r14                /* k budget = 8*nk                */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
.Lk4:
        vbroadcastsd (%rax), %ymm4              /* A[i0][k]   */
        vbroadcastsd (%rax,%r12), %ymm5         /* A[i0+1][k] */
        vbroadcastsd (%rax,%r12,2), %ymm6       /* A[i0+2][k] */
        vbroadcastsd (%r10,%r12,2), %ymm7       /* A[i0+3][k] */
        vmovupd (%rcx), %ymm8                   /* B[k][j..j+3] */
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm8, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmulpd  %ymm8, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $8, %rax
        addq    $8, %r10
        addq    %r13, %rcx
        subq    $8, %r14
        jnz     .Lk4

        /* C[i][j..j+3] = alpha*acc + beta*C[i][j..j+3]                   */
        leaq    (%r15,%rbx), %rax
        vmovupd (%rax), %ymm4
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%rax)
        addq    %r13, %rax
        vmovupd (%rax), %ymm4
        vmulpd  %ymm14, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        vmovupd %ymm1, (%rax)
        addq    %r13, %rax
        vmovupd (%rax), %ymm4
        vmulpd  %ymm14, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2
        vmovupd %ymm2, (%rax)
        addq    %r13, %rax
        vmovupd (%rax), %ymm4
        vmulpd  %ymm14, %ymm3, %ymm3
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%rax)

        addq    $32, %rbx
        decq    %rbp
        jnz     .Ljblk

/* ------- leftover columns (0..3) of these four rows ---------------- */
.Ltail:
        cmpq    %r13, %rbx                /* all columns done?              */
        je      .Lnextblk
        movq    %r8, %rax                 /* A row pointer                  */
        movq    %r15, %rsi                /* C row pointer                  */
        movq    $4, %rbp                  /* four rows                      */
.Ltailrow:
        /* ---- per-row kernel, columns %rbx .. %r13 ---- */
        movq    %rbx, %rdx                          /* column offset      */
.Lap4:
        movq    %r13, %rcx
        subq    %rdx, %rcx
        cmpq    $32, %rcx
        jb      .Lap2
        movq    %rax, %r10                          /* &A[i][k]           */
        leaq    (%r9,%rdx), %r11                    /* &B[0][j]           */
        movq    %r12, %r14                          /* budget = 8*nk      */
        vxorpd  %ymm0, %ymm0, %ymm0
.Lak4:
        vbroadcastsd (%r10), %ymm4
        vmovupd (%r11), %ymm8
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $8, %r10
        addq    %r13, %r11
        subq    $8, %r14
        jnz     .Lak4
        leaq    (%rsi,%rdx), %rcx
        vmovupd (%rcx), %ymm8
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        addq    $32, %rdx
        jmp     .Lap4
.Lap2:
        movq    %r13, %rcx
        subq    %rdx, %rcx
        cmpq    $16, %rcx
        jb      .Lap1
        movq    %rax, %r10
        leaq    (%r9,%rdx), %r11
        movq    %r12, %r14
        vxorpd  %xmm0, %xmm0, %xmm0
.Lak2:
        vmovddup (%r10), %xmm4              /* splat A[i][k] over 2 lanes  */
        vmovupd (%r11), %xmm8
        vmulpd  %xmm8, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        addq    $8, %r10
        addq    %r13, %r11
        subq    $8, %r14
        jnz     .Lak2
        leaq    (%rsi,%rdx), %rcx
        vmovupd (%rcx), %xmm8
        vmulpd  %xmm14, %xmm0, %xmm0
        vmulpd  %xmm15, %xmm8, %xmm8
        vaddpd  %xmm8, %xmm0, %xmm0
        vmovupd %xmm0, (%rcx)
        addq    $16, %rdx
.Lap1:
        movq    %r13, %rcx
        subq    %rdx, %rcx
        jz      .Laend
        movq    %rax, %r10
        leaq    (%r9,%rdx), %r11
        movq    %r12, %r14
        vxorpd  %xmm0, %xmm0, %xmm0
.Lak1:
        vmovsd  (%r10), %xmm4
        vmulsd  (%r11), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %r10
        addq    %r13, %r11
        subq    $8, %r14
        jnz     .Lak1
        leaq    (%rsi,%rdx), %rcx
        vmovsd  (%rcx), %xmm8
        vmulsd  %xmm14, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
.Laend:
        /* ---- end of the per-row kernel ---- */
        addq    %r12, %rax                /* next row of A                  */
        addq    %r13, %rsi                /* next row of C                  */
        decq    %rbp
        jnz     .Ltailrow

.Lnextblk:
        leaq    (%r8,%r12,4), %r8         /* next block of 4 A rows         */
        leaq    (%r15,%r13,4), %r15       /* next block of 4 C rows         */
        subq    $4, %rdi
        cmpq    $4, %rdi
        jge     .Lrowblk

/* ======================= leftover rows (0..3) ====================== */
.Lleftrows:
        testq   %rdi, %rdi
        jz      .Ldone
        xorl    %ebx, %ebx                /* J = 0 (whole row)              */
.Lleftrow:
        movq    %r8, %rax
        movq    %r15, %rsi
        /* ---- per-row kernel, columns 0 .. %r13 ---- */
        movq    %rbx, %rdx                          /* column offset      */
.Lbp4:
        movq    %r13, %rcx
        subq    %rdx, %rcx
        cmpq    $32, %rcx
        jb      .Lbp2
        movq    %rax, %r10                          /* &A[i][k]           */
        leaq    (%r9,%rdx), %r11                    /* &B[0][j]           */
        movq    %r12, %r14                          /* budget = 8*nk      */
        vxorpd  %ymm0, %ymm0, %ymm0
.Lbk4:
        vbroadcastsd (%r10), %ymm4
        vmovupd (%r11), %ymm8
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $8, %r10
        addq    %r13, %r11
        subq    $8, %r14
        jnz     .Lbk4
        leaq    (%rsi,%rdx), %rcx
        vmovupd (%rcx), %ymm8
        vmulpd  %ymm14, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        addq    $32, %rdx
        jmp     .Lbp4
.Lbp2:
        movq    %r13, %rcx
        subq    %rdx, %rcx
        cmpq    $16, %rcx
        jb      .Lbp1
        movq    %rax, %r10
        leaq    (%r9,%rdx), %r11
        movq    %r12, %r14
        vxorpd  %xmm0, %xmm0, %xmm0
.Lbk2:
        vmovddup (%r10), %xmm4              /* splat A[i][k] over 2 lanes  */
        vmovupd (%r11), %xmm8
        vmulpd  %xmm8, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        addq    $8, %r10
        addq    %r13, %r11
        subq    $8, %r14
        jnz     .Lbk2
        leaq    (%rsi,%rdx), %rcx
        vmovupd (%rcx), %xmm8
        vmulpd  %xmm14, %xmm0, %xmm0
        vmulpd  %xmm15, %xmm8, %xmm8
        vaddpd  %xmm8, %xmm0, %xmm0
        vmovupd %xmm0, (%rcx)
        addq    $16, %rdx
.Lbp1:
        movq    %r13, %rcx
        subq    %rdx, %rcx
        jz      .Lbend
        movq    %rax, %r10
        leaq    (%r9,%rdx), %r11
        movq    %r12, %r14
        vxorpd  %xmm0, %xmm0, %xmm0
.Lbk1:
        vmovsd  (%r10), %xmm4
        vmulsd  (%r11), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %r10
        addq    %r13, %r11
        subq    $8, %r14
        jnz     .Lbk1
        leaq    (%rsi,%rdx), %rcx
        vmovsd  (%rcx), %xmm8
        vmulsd  %xmm14, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
.Lbend:
        /* ---- end of the per-row kernel ---- */
        addq    %r12, %r8                 /* next row of A                  */
        addq    %r13, %r15                /* next row of C                  */
        decq    %rdi
        jnz     .Lleftrow

/* ============================== epilogue =========================== */
.Ldone:
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
