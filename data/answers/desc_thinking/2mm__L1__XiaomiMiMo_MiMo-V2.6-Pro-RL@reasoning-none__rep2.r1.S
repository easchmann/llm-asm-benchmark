/*
 * mm2 - Matrix multiply, add scaled result to scaled accumulator
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * Algorithm:
 *   1. tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]     (A: ni x nk, B: nk x nj)
 *   2. D[i][j]   = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]   (tmp: ni x nj, C: nj x nl, D: ni x nl)
 *
 * All matrices are stored row-major.
 *
 * Register/stack map on entry (System V AMD64 ABI):
 *   rdi=ni, rsi=nj, rdx=nk, rcx=nl
 *   xmm0=alpha, xmm1=beta
 *   r8=tmp, r9=A
 *   stack entry: ret, B, C, D   (i.e. arg-B at 8(%rsp), arg-C at 16(%rsp), arg-D at 24(%rsp))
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
        /* 6 pushes, 48 bytes.  On entry RSP+8 ≡ 0 mod 16.
           After pushes RSP ≡ 8 mod 16.  Subtract 56 => RSP ≡ 0 mod 16.
           Local stack slots (relative to new RSP):
              0   : alpha
              8   : beta
              16  : tmp
              24  : A
              32  : B
              40  : C
              48  : D
              56  : B (original stack arg)
              64  : C
              72  : D
         */
        subq    $56, %rsp

        /* Copy incoming args to locals */
        vmovsd  %xmm0, (%rsp)             /* alpha */
        vmovsd  %xmm1, 8(%rsp)            /* beta */
        movq    %r8,  16(%rsp)            /* tmp */
        movq    %r9,  24(%rsp)            /* A */
        movq    8(%rsp), %rax
        /* Wait, stack args must be read before we clobber their location.
           Original stack: entry RSP points to return address, entry RSP+8 = B,
           entry RSP+16 = C, entry RSP+24 = D.
           New RSP = entry RSP - 48 - 56 = entry RSP - 104.
           So B is at new_RSP + 104 + 8 = new_RSP + 112. */
        movq    112(%rsp), %rax           /* B */
        movq    %rax, 32(%rsp)
        movq    120(%rsp), %rax           /* C */
        movq    %rax, 40(%rsp)
        movq    128(%rsp), %rax           /* D */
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

        /* rowA_i = A + i*nk */
        movq    %r15, %rax
        imulq   %r13, %rax
        leaq    24(%rsp), %rdx
        movq    (%rdx), %rdx              /* rdx = A */
        leaq    (%rdx, %rax, 8), %r8      /* r8 = &A[i][0] */

        /* rowTmp_i = tmp + i*nj */
        movq    %r15, %rax
        imulq   %r12, %rax
        movq    16(%rsp), %rdx            /* rdx = tmp */
        leaq    (%rdx, %rax, 8), %r9      /* r9 = &tmp[i][0] */

        /* for j in 0..nj-1 */
        xorq    %r10, %r10                /* j = 0 */
L_j1:
        cmpq    %r12, %r10
        jge     L_j1_end

        movq    32(%rsp), %rdx            /* rdx = B */

        /* Four scalar accumulators for unrolled k */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        movq    %r13, %r11                /* r11 = nk */
        cmpq    $4, %r11
        jl      L_k1_tail

        movq    %r11, %rcx
        andq    $-4, %rcx                 /* rcx = nk & ~3 (bounded) */
        xorq    %rax, %rax                /* k = 0 */

L_k1_unroll:
        cmpq    %rcx, %rax
        jge     L_k1_tail_entry

        /* k */
        vmovsd  (%r8, %rax, 8), %xmm4     /* a0 */
        movq    %rax, %rsi
        imulq   %r12, %rsi                /* k*nj */
        addq    %r10, %rsi                /* k*nj + j */
        vmovsd  (%rdx, %rsi, 8), %xmm5    /* b0 */
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        /* k+1 */
        movq    %rax, %rsi
        incq    %rsi
        imulq   %r12, %rsi
        addq    %r10, %rsi
        vmovsd  (%rdx, %rsi, 8), %xmm5
        vmovsd  8(%r8, %rax, 8), %xmm4
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1

        /* k+2 */
        movq    %rax, %rsi
        addq    $2, %rsi
        imulq   %r12, %rsi
        addq    %r10, %rsi
        vmovsd  (%rdx, %rsi, 8), %xmm5
        vmovsd  16(%r8, %rax, 8), %xmm4
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        /* k+3 */
        movq    %rax, %rsi
        addq    $3, %rsi
        imulq   %r12, %rsi
        addq    %r10, %rsi
        vmovsd  (%rdx, %rsi, 8), %xmm5
        vmovsd  24(%r8, %rax, 8), %xmm4
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        addq    $4, %rax
        jmp     L_k1_unroll

L_k1_tail_entry:
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0

L_k1_tail:
        cmpq    %r13, %rax
        jge     L_k1_done

        movq    %r13, %rcx                /* rcx = nk */

L_k1_tail_loop:
        cmpq    %rcx, %rax
        jge     L_k1_done

        vmovsd  (%r8, %rax, 8), %xmm4
        movq    %rax, %rsi
        imulq   %r12, %rsi
        addq    %r10, %rsi
        vmovsd  (%rdx, %rsi, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        incq    %rax
        jmp     L_k1_tail_loop

L_k1_done:
        vmovsd  (%rsp), %xmm7             /* alpha */
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9, %r10, 8)     /* tmp[i][j] = alpha * sum */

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

        /* rowTmp_i = tmp + i*nj */
        movq    %r15, %rax
        imulq   %r12, %rax
        movq    16(%rsp), %rdx            /* rdx = tmp */
        leaq    (%rdx, %rax, 8), %r8      /* r8 = &tmp[i][0] */

        /* rowD_i = D + i*nl */
        movq    %r15, %rax
        imulq   %r14, %rax
        movq    48(%rsp), %rdx            /* rdx = D */
        leaq    (%rdx, %rax, 8), %r9      /* r9 = &D[i][0] */

        /* for j in 0..nl-1 */
        xorq    %r10, %r10                /* j = 0 */
L_j2:
        cmpq    %r14, %r10
        jge     L_j2_end

        movq    40(%rsp), %rdx            /* rdx = C */

        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3

        movq    %r12, %r11                /* r11 = nj (k range) */
        cmpq    $4, %r11
        jl      L_k2_tail

        movq    %r11, %rcx
        andq    $-4, %rcx
        xorq    %rax, %rax                /* k = 0 */

L_k2_unroll:
        cmpq    %rcx, %rax
        jge     L_k2_tail_entry

        /* k */
        vmovsd  (%r8, %rax, 8), %xmm4     /* t0 */
        movq    %rax, %rsi
        imulq   %r14, %rsi                /* k*nl */
        addq    %r10, %rsi                /* k*nl + j */
        vmovsd  (%rdx, %rsi, 8), %xmm5    /* c0 */
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        /* k+1 */
        movq    %rax, %rsi
        incq    %rsi
        imulq   %r14, %rsi
        addq    %r10, %rsi
        vmovsd  (%rdx, %rsi, 8), %xmm5
        vmovsd  8(%r8, %rax, 8), %xmm4
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm1, %xmm1

        /* k+2 */
        movq    %rax, %rsi
        addq    $2, %rsi
        imulq   %r14, %rsi
        addq    %r10, %rsi
        vmovsd  (%rdx, %rsi, 8), %xmm5
        vmovsd  16(%r8, %rax, 8), %xmm4
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2

        /* k+3 */
        movq    %rax, %rsi
        addq    $3, %rsi
        imulq   %r14, %rsi
        addq    %r10, %rsi
        vmovsd  (%rdx, %rsi, 8), %xmm5
        vmovsd  24(%r8, %rax, 8), %xmm4
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3

        addq    $4, %rax
        jmp     L_k2_unroll

L_k2_tail_entry:
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0

L_k2_tail:
        cmpq    %r12, %rax
        jge     L_k2_done

        movq    %r12, %rcx                /* rcx = nj */

L_k2_tail_loop:
        cmpq    %rcx, %rax
        jge     L_k2_done

        vmovsd  (%r8, %rax, 8), %xmm4
        movq    %rax, %rsi
        imulq   %r14, %rsi
        addq    %r10, %rsi
        vmovsd  (%rdx, %rsi, 8), %xmm5
        vmulsd  %xmm4, %xmm5, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0

        incq    %rax
        jmp     L_k2_tail_loop

L_k2_done:
        /* D[i][j] = beta * D[i][j] + sum */
        vmovsd  (%r9, %r10, 8), %xmm6     /* old D[i][j] */
        vmovsd  8(%rsp), %xmm7            /* beta */
        vmulsd  %xmm6, %xmm7, %xmm6       /* beta * D */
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
