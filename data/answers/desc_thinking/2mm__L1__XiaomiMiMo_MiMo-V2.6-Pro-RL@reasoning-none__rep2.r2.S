/*
 * mm2 - Matrix multiply, add scaled result to scaled accumulator
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * Algorithm:
 *   1. tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
 *   2. D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
 */

.section .text
.globl mm2
.p2align 4
mm2:
        /* Save callee-saved registers */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* 6 pushes = 48 bytes. Entry RSP+8 ≡ 0 mod 16.
           After pushes RSP ≡ 8 mod 16. Subtract 56 => RSP ≡ 0 mod 16.
           Stack args: B at new_RSP+112, C at new_RSP+120, D at new_RSP+128 */
        subq    $56, %rsp

        /* Store args to local stack: */
        /* 0:alpha, 8:beta, 16:tmp, 24:A, 32:B, 40:C, 48:D */
        vmovsd  %xmm0, (%rsp)             /* alpha */
        vmovsd  %xmm1, 8(%rsp)            /* beta */
        movq    %r8,  16(%rsp)            /* tmp */
        movq    %r9,  24(%rsp)            /* A */
        movq    112(%rsp), %rax           /* B from stack */
        movq    %rax, 32(%rsp)
        movq    120(%rsp), %rax           /* C from stack */
        movq    %rax, 40(%rsp)
        movq    128(%rsp), %rax           /* D from stack */
        movq    %rax, 48(%rsp)

        movq    %rdi, %rbp                /* rbp = ni */
        movq    %rsi, %r12                /* r12 = nj */
        movq    %rdx, %r13                /* r13 = nk */
        movq    %rcx, %r14                /* r14 = nl */

        /* ================= Part 1: tmp = alpha * A * B ================= */
        xorq    %r15, %r15                /* i = 0 */
L_i1:
        cmpq    %rbp, %r15
        jge     L_i1_end

        /* r8 = &A[i][0] */
        movq    %r15, %rax
        imulq   %r13, %rax                /* i*nk */
        movq    24(%rsp), %rdx            /* A */
        leaq    (%rdx, %rax, 8), %r8

        /* r9 = &tmp[i][0] */
        movq    %r15, %rax
        imulq   %r12, %rax                /* i*nj */
        movq    16(%rsp), %rdx            /* tmp */
        leaq    (%rdx, %rax, 8), %r9

        xorq    %r10, %r10                /* j = 0 */
L_j1:
        cmpq    %r12, %r10
        jge     L_j1_end

        movq    32(%rsp), %rdx            /* rdx = B */

        /* Zero accumulators */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        /* Prepare loop bounds */
        movq    %r13, %rax                /* rax = nk */
        andq    $-4, %rax                 /* rax = nk & ~3 */
        xorq    %rsi, %rsi                /* rsi = k = 0 */

        testq   %rax, %rax
        jz      L_k1_tail                 /* skip unroll if nk < 4 */

L_k1_unroll:
        # k = rsi
        vmovsd  (%r8, %rsi, 8), %xmm4     /* A[i][k] */
        movq    %rsi, %rcx
        imulq   %r12, %rcx                /* k*nj */
        addq    %r10, %rcx                /* k*nj + j */
        vmovsd  (%rdx, %rcx, 8), %xmm5    /* B[k][j] */
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        # k+1
        vmovsd  8(%r8, %rsi, 8), %xmm4
        movq    %rsi, %rcx
        incq    %rcx
        imulq   %r12, %rcx
        addq    %r10, %rcx
        vmovsd  (%rdx, %rcx, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1

        # k+2
        vmovsd  16(%r8, %rsi, 8), %xmm4
        movq    %rsi, %rcx
        addq    $2, %rcx
        imulq   %r12, %rcx
        addq    %r10, %rcx
        vmovsd  (%rdx, %rcx, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        # k+3
        vmovsd  24(%r8, %rsi, 8), %xmm4
        movq    %rsi, %rcx
        addq    $3, %rcx
        imulq   %r12, %rcx
        addq    %r10, %rcx
        vmovsd  (%rdx, %rcx, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        addq    $4, %rsi
        cmpq    %rax, %rsi
        jl      L_k1_unroll

        /* Combine 4 accumulators */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0

L_k1_tail:
        /* rsi = k (starts at nk&~3 if we came from unroll, or 0 if we skipped) */
        testq   %rsi, %rsi
        jnz     L_k1_tail_check
        /* If we skipped unroll, rsi=0, but rax might not be 0 here - reset */
L_k1_tail_check:
        cmpq    %r13, %rsi
        jge     L_k1_done

L_k1_tail_loop:
        vmovsd  (%r8, %rsi, 8), %xmm4
        movq    %rsi, %rcx
        imulq   %r12, %rcx
        addq    %r10, %rcx
        vmovsd  (%rdx, %rcx, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        incq    %rsi
        cmpq    %r13, %rsi
        jl      L_k1_tail_loop

L_k1_done:
        vmovsd  (%rsp), %xmm7             /* alpha */
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9, %r10, 8)

        incq    %r10
        jmp     L_j1
L_j1_end:
        incq    %r15
        jmp     L_i1
L_i1_end:

        /* ================= Part 2: D = beta*D + tmp*C ================= */
        xorq    %r15, %r15                /* i = 0 */
L_i2:
        cmpq    %rbp, %r15
        jge     L_i2_end

        /* r8 = &tmp[i][0] */
        movq    %r15, %rax
        imulq   %r12, %rax                /* i*nj */
        movq    16(%rsp), %rdx            /* tmp */
        leaq    (%rdx, %rax, 8), %r8

        /* r9 = &D[i][0] */
        movq    %r15, %rax
        imulq   %r14, %rax                /* i*nl */
        movq    48(%rsp), %rdx            /* D */
        leaq    (%rdx, %rax, 8), %r9

        xorq    %r10, %r10                /* j = 0 */
L_j2:
        cmpq    %r14, %r10
        jge     L_j2_end

        movq    40(%rsp), %rdx            /* rdx = C */

        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        /* Unrolled loop over k=0..nj-1 */
        movq    %r12, %rax                /* rax = nj */
        andq    $-4, %rax                 /* rax = nj & ~3 */
        xorq    %rsi, %rsi                /* rsi = k = 0 */

        testq   %rax, %rax
        jz      L_k2_tail                 /* skip unroll if nj < 4 */

L_k2_unroll:
        # k = rsi
        vmovsd  (%r8, %rsi, 8), %xmm4     /* tmp[i][k] */
        movq    %rsi, %rcx
        imulq   %r14, %rcx                /* k*nl */
        addq    %r10, %rcx                /* k*nl + j */
        vmovsd  (%rdx, %rcx, 8), %xmm5    /* C[k][j] */
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        # k+1
        vmovsd  8(%r8, %rsi, 8), %xmm4
        movq    %rsi, %rcx
        incq    %rcx
        imulq   %r14, %rcx
        addq    %r10, %rcx
        vmovsd  (%rdx, %rcx, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1

        # k+2
        vmovsd  16(%r8, %rsi, 8), %xmm4
        movq    %rsi, %rcx
        addq    $2, %rcx
        imulq   %r14, %rcx
        addq    %r10, %rcx
        vmovsd  (%rdx, %rcx, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        # k+3
        vmovsd  24(%r8, %rsi, 8), %xmm4
        movq    %rsi, %rcx
        addq    $3, %rcx
        imulq   %r14, %rcx
        addq    %r10, %rcx
        vmovsd  (%rdx, %rcx, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        addq    $4, %rsi
        cmpq    %rax, %rsi
        jl      L_k2_unroll

        /* Combine 4 accumulators */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0

L_k2_tail:
        /* rsi = k (starts at nj&~3 if unroll ran, or 0 if skipped) */
        cmpq    %r12, %rsi
        jge     L_k2_done

L_k2_tail_loop:
        vmovsd  (%r8, %rsi, 8), %xmm4
        movq    %rsi, %rcx
        imulq   %r14, %rcx
        addq    %r10, %rcx
        vmovsd  (%rdx, %rcx, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        incq    %rsi
        cmpq    %r12, %rsi
        jl      L_k2_tail_loop

L_k2_done:
        /* D[i][j] = beta * D[i][j] + sum */
        vmovsd  (%r9, %r10, 8), %xmm6     /* old D[i][j] */
        vmovsd  8(%rsp), %xmm7            /* beta */
        vmulsd  %xmm6, %xmm7, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9, %r10, 8)

        incq    %r10
        jmp     L_j2
L_j2_end:
        incq    %r15
        jmp     L_i2
L_i2_end:

        /* Epilogue */
        vzeroupper
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
