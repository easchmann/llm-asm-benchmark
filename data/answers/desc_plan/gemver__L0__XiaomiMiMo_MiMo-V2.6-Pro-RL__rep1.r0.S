/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1,
 *             const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z)
 *
 * GNU assembler, AT&T syntax, x86-64 System V (Linux), AVX (no AVX-512).
 * All loads/stores use unaligned forms; nothing else is called.
 */

        .text


/* ------------------------------------------------------------------
 * helper macros used by phase 4 (w += alpha * A * x)
 *   ymm0          = broadcast(alpha)
 *   ymm9 / ymm10  = x[j..j+3] / x[j+4..j+7]
 *   %rax          = current j
 * ------------------------------------------------------------------ */

        .macro DOTROW8 row, acca, accb
        vmovupd  (\row,%rax,8), %ymm11
        vmulpd   %ymm0, %ymm11, %ymm11          /* alpha * A[i,j] */
        vmulpd   %ymm9, %ymm11, %ymm11          /* (alpha*A) * x[j] */
        vaddpd   %ymm11, \acca, \acca
        vmovupd  32(\row,%rax,8), %ymm11
        vmulpd   %ymm0, %ymm11, %ymm11
        vmulpd   %ymm10, %ymm11, %ymm11
        vaddpd   %ymm11, \accb, \accb
        .endm

        .macro DOTROW4 row, acca
        vmovupd  (\row,%rax,8), %ymm11
        vmulpd   %ymm0, %ymm11, %ymm11
        vmulpd   %ymm9, %ymm11, %ymm11
        vaddpd   %ymm11, \acca, \acca
        .endm

        /* reduce one row's accumulators, add the scalar j tail and w[i] */
        .macro FINISHROW rowptr, wexpr, acca, accb, lowa
        vaddpd   \accb, \acca, \acca
        vextractf128 $1, \acca, %xmm15
        vaddpd   %xmm15, \lowa, %xmm15           /* [s0+s2, s1+s3] */
        vpermilpd $1, %xmm15, %xmm13
        vaddsd   %xmm13, %xmm15, %xmm13          /* full vector sum */
        movq     %rax, %r10
        jmp      2f
1:
        vmovsd   (\rowptr,%r10,8), %xmm15
        vmulsd   %xmm14, %xmm15, %xmm15          /* alpha * A[i,j] */
        vmovsd   (%r13,%r10,8), %xmm12
        vmulsd   %xmm12, %xmm15, %xmm15          /* (alpha*A) * x[j] */
        vaddsd   %xmm13, %xmm15, %xmm13
        incq     %r10
2:
        cmpq     %r15, %r10
        jl       1b
        vmovsd   \wexpr, %xmm15
        vaddsd   %xmm13, %xmm15, %xmm15          /* w[i] + sum */
        vmovsd   %xmm15, \wexpr
        .endm


        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp

        vmovsd  %xmm0, (%rsp)                    /* alpha */
        vmovsd  %xmm1, 8(%rsp)                   /* beta  */

        movq    %rdi, %r15                       /* n            */
        movq    %rdi, %rbx
        shlq    $3, %rbx                         /* 8*n (row bytes) */
        movq    %rsi, %r12                       /* A            */
        movq    88(%rsp), %r14                   /* w            */
        movq    96(%rsp), %r13                   /* x            */
        movq    %r15, %r11
        andq    $-4, %r11                        /* n4 = n & ~3  */


/* ================= phase 1 : A += u1*v1' + u2*v2' ================= */

        xorq    %rax, %rax                       /* i */
        xorq    %rsi, %rsi                       /* i*8n */
        .p2align 4
.L1_outer:
        cmpq    %r15, %rax
        jge     .L1_done
        leaq    (%r12,%rsi), %rbp                /* A row pointer */
        vbroadcastsd (%rdx,%rax,8), %ymm0        /* u1[i] */
        vbroadcastsd (%r8,%rax,8), %ymm2         /* u2[i] */

        xorq    %rdi, %rdi                       /* j */
        cmpq    %r11, %rdi
        jge     .L1_tail
        .p2align 4
.L1_vec:
        vmovupd (%rbp,%rdi,8), %ymm1             /* A[i,j..j+3] */
        vmovupd (%rcx,%rdi,8), %ymm3             /* v1 chunk */
        vmulpd  %ymm0, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd (%r9,%rdi,8), %ymm3              /* v2 chunk */
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm1, (%rbp,%rdi,8)
        addq    $4, %rdi
        cmpq    %r11, %rdi
        jl      .L1_vec

.L1_tail:
        movq    %r11, %rdi
        cmpq    %r15, %rdi
        jge     .L1_next
        vmovsd  (%rdx,%rax,8), %xmm3             /* u1[i] */
        vmovsd  (%r8,%rax,8), %xmm4              /* u2[i] */
        .p2align 4
.L1_tail_loop:
        vmovsd  (%rbp,%rdi,8), %xmm1
        vmovsd  (%rcx,%rdi,8), %xmm5
        vmulsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm1, %xmm5, %xmm5
        vmovsd  (%r9,%rdi,8), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm5, %xmm5
        vmovsd  %xmm5, (%rbp,%rdi,8)
        incq    %rdi
        cmpq    %r15, %rdi
        jl      .L1_tail_loop

.L1_next:
        addq    %rbx, %rsi
        incq    %rax
        jmp     .L1_outer
.L1_done:


/* ================= phase 2 : x += beta * A' * y =================== */

        movq    104(%rsp), %rdi                  /* y */
        vbroadcastsd 8(%rsp), %ymm7             /* broadcast(beta) */
        vmovsd  8(%rsp), %xmm9                   /* beta scalar */

        xorq    %rax, %rax                       /* j */
        xorq    %rsi, %rsi                       /* j*8n */
        .p2align 4
.L2_outer:
        cmpq    %r15, %rax
        jge     .L2_done
        leaq    (%r12,%rsi), %rbp                /* A row j */
        vbroadcastsd (%rdi,%rax,8), %ymm8        /* y[j] */

        xorq    %r10, %r10                       /* i */
        cmpq    %r11, %r10
        jge     .L2_tail
        .p2align 4
.L2_vec:
        vmovupd (%rbp,%r10,8), %ymm1             /* A[j,i..i+3] */
        vmulpd  %ymm7, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm1, %ymm1
        vmovupd (%r13,%r10,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%r10,8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jl      .L2_vec

.L2_tail:
        movq    %r11, %r10
        cmpq    %r15, %r10
        jge     .L2_next
        vmovsd  (%rdi,%rax,8), %xmm8             /* y[j] scalar */
        .p2align 4
.L2_tail_loop:
        vmovsd  (%rbp,%r10,8), %xmm1
        vmulsd  %xmm9, %xmm1, %xmm1
        vmulsd  %xmm8, %xmm1, %xmm1
        vmovsd  (%r13,%r10,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%r10,8)
        incq    %r10
        cmpq    %r15, %r10
        jl      .L2_tail_loop

.L2_next:
        addq    %rbx, %rsi
        incq    %rax
        jmp     .L2_outer
.L2_done:


/* ==================== phase 3 : x += z ========================== */

        movq    112(%rsp), %rdi                  /* z */
        xorq    %r10, %r10
        cmpq    %r11, %r10
        jge     .L3_tail
        .p2align 4
.L3_vec:
        vmovupd (%r13,%r10,8), %ymm1
        vmovupd (%rdi,%r10,8), %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%r13,%r10,8)
        addq    $4, %r10
        cmpq    %r11, %r10
        jl      .L3_vec

.L3_tail:
        movq    %r11, %r10
        cmpq    %r15, %r10
        jge     .L3_done
        .p2align 4
.L3_tail_loop:
        vmovsd  (%r13,%r10,8), %xmm1
        vmovsd  (%rdi,%r10,8), %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%r13,%r10,8)
        incq    %r10
        cmpq    %r15, %r10
        jl      .L3_tail_loop
.L3_done:


/* ==================== phase 4 : w += alpha * A * x ============== */

        vbroadcastsd (%rsp), %ymm0               /* broadcast(alpha) */
        vmovsd  (%rsp), %xmm14                   /* alpha scalar */

        xorq    %r8, %r8                         /* row block base */
        movq    %r12, %rdi                       /* row 0 pointer */
        movq    %r14, %rbp                       /* w pointer */
        cmpq    %r11, %r8
        jge     .L4_tail_rows

        .p2align 4
.L4_blocks:
        leaq    (%rdi,%rbx), %rsi                /* row 1 */
        leaq    (%rsi,%rbx), %rcx                /* row 2 */
        leaq    (%rcx,%rbx), %r9                 /* row 3 */

        vxorpd  %ymm1, %ymm1, %ymm1              /* acc r0 a */
        vxorpd  %ymm2, %ymm2, %ymm2              /* acc r0 b */
        vxorpd  %ymm3, %ymm3, %ymm3              /* acc r1 a */
        vxorpd  %ymm4, %ymm4, %ymm4              /* acc r1 b */
        vxorpd  %ymm5, %ymm5, %ymm5              /* acc r2 a */
        vxorpd  %ymm6, %ymm6, %ymm6              /* acc r2 b */
        vxorpd  %ymm7, %ymm7, %ymm7              /* acc r3 a */
        vxorpd  %ymm8, %ymm8, %ymm8              /* acc r3 b */

        xorq    %rax, %rax                       /* j */
        movq    %r11, %r10
        shrq    $3, %r10                         /* 8-element chunks */
        testq   %r10, %r10
        jz      .L4_b_vec1
        .p2align 4
.L4_b_vec2:
        vmovupd (%r13,%rax,8), %ymm9
        vmovupd 32(%r13,%rax,8), %ymm10
        DOTROW8 %rdi, %ymm1, %ymm2
        DOTROW8 %rsi, %ymm3, %ymm4
        DOTROW8 %rcx, %ymm5, %ymm6
        DOTROW8 %r9,  %ymm7, %ymm8
        addq    $8, %rax
        decq    %r10
        jnz     .L4_b_vec2

.L4_b_vec1:
        testq   $4, %r11
        jz      .L4_b_fin
        vmovupd (%r13,%rax,8), %ymm9
        DOTROW4 %rdi, %ymm1
        DOTROW4 %rsi, %ymm3
        DOTROW4 %rcx, %ymm5
        DOTROW4 %r9,  %ymm7
        addq    $4, %rax

.L4_b_fin:
        FINISHROW %rdi, (%rbp),     %ymm1, %ymm2, %xmm1
        FINISHROW %rsi, 8(%rbp),    %ymm3, %ymm4, %xmm3
        FINISHROW %rcx, 16(%rbp),   %ymm5, %ymm6, %xmm5
        FINISHROW %r9,  24(%rbp),   %ymm7, %ymm8, %xmm7

        addq    $32, %rbp                        /* 4 w elements */
        leaq    (%r9,%rbx), %rdi                 /* next row 0 */
        addq    $4, %r8
        cmpq    %r11, %r8
        jl      .L4_blocks


        /* remaining rows (n & 3 of them), one row at a time */
.L4_tail_rows:
        movq    %r11, %r8
        cmpq    %r15, %r8
        jge     .L4_end
        .p2align 4
.L4_row_loop:
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2

        xorq    %rax, %rax
        movq    %r11, %r10
        shrq    $3, %r10
        testq   %r10, %r10
        jz      .L4_r_vec1
        .p2align 4
.L4_r_vec2:
        vmovupd (%r13,%rax,8), %ymm9
        vmovupd 32(%r13,%rax,8), %ymm10
        DOTROW8 %rdi, %ymm1, %ymm2
        addq    $8, %rax
        decq    %r10
        jnz     .L4_r_vec2

.L4_r_vec1:
        testq   $4, %r11
        jz      .L4_r_fin
        vmovupd (%r13,%rax,8), %ymm9
        DOTROW4 %rdi, %ymm1
        addq    $4, %rax

.L4_r_fin:
        FINISHROW %rdi, (%rbp), %ymm1, %ymm2, %xmm1

        addq    %rbx, %rdi
        addq    $8, %rbp
        incq    %r8
        cmpq    %r15, %r8
        jl      .L4_row_loop

.L4_end:
        vzeroupper

        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
