/*
 * mm3 -- three chained matrix multiplications
 *
 *   void mm3(long ni, long nj, long nk, long nl, long nm,
 *            double *E, const double *A, const double *B,
 *            double *F, const double *C, const double *D, double *G);
 *
 *   E = A * B     A: ni x nk,  B: nk x nj,  E: ni x nj
 *   F = C * D     C: nj x nm,  D: nm x nl,  F: nj x nl
 *   G = E * F     E: ni x nj,  F: nj x nl,  G: ni x nl
 *
 * All matrices are row major: element (i,j) of a matrix with c columns
 * is at index i*c + j.  E and F are scratch, G is write only.
 *
 * System V AMD64 ABI:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
 *   8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F, 32(%rsp) = C,
 *   40(%rsp) = D, 48(%rsp) = G
 *
 * After the six callee-saved registers are pushed (48 bytes) the stack
 * arguments sit at:  A 56(%rsp), B 64(%rsp), F 72(%rsp),
 *                    C 80(%rsp), D 88(%rsp), G 96(%rsp).
 *
 * The sizes stay in rdi/rsi/rdx/rcx/r8 and E stays in r9 for the whole
 * function (the kernel never writes those registers), so each product
 * can be computed in place from the originals:
 *
 *   1) X = E, Y = A, Z = B : p = ni, r = nk, q = nj
 *   2) X = F, Y = C, Z = D : p = nj, r = nm, q = nl
 *   3) X = G, Y = E, Z = F : p = ni, r = nj, q = nl
 *
 * Only AVX (256-bit FP) is used, no FMA, no AVX-512, and every output
 * element accumulates its products in increasing k, exactly as in the
 * C code, so the results are bit identical to the C version.
 */

        .text

/* =====================================================================
 * kern pfx, Xsrc, Ysrc, Zsrc, p_reg, r_reg, q_reg
 *
 *   X (p x q) = Y (p x r) * Z (r x q),  all row major.
 *
 *   p_reg : rows of X and Y             (rdi / rsi)
 *   r_reg : shared dimension            (rdx / r8 / rsi)
 *   q_reg : columns of X and Z          (rsi / rcx)
 *   Xsrc / Ysrc / Zsrc : base pointers (register or memory operand)
 *
 * Clobbers rax, rbx, rbp, r10, r12..r15 and ymm0..ymm2.
 * Never touches rdi, rsi, rdx, rcx, r8, r9 or the stack.
 *
 * For each row of X the kernel walks the columns of that row in blocks
 * of 4 (blocks of vectors) plus a scalar tail.  For one block:
 *
 *      acc = 0
 *      for k = 0 .. r-1:  acc += Y[i][k] * Z[k][j..j+3]
 *      X[i][j..j+3] = acc
 *
 * The accumulator lives in ymm1, so each output element is written
 * exactly once and always lies inside the matrix (j < q).  The order
 * of the additions over k is increasing, as in the C code.
 * =====================================================================
 */
        .macro  kern pfx, Xsrc, Ysrc, Zsrc, p_reg, r_reg, q_reg

        movq    \Xsrc,  %r13            /* r13 = current row of X   */
        movq    \Ysrc,  %r14            /* r14 = current row of Y   */
        movq    \Zsrc,  %r12            /* r12 = base of Z          */
        movq    \p_reg, %rbx            /* rbx = rows left          */
        movq    \q_reg, %r10
        andq    $-4,    %r10            /* r10 = q & ~3             */

.L\pfx\()_rows:
        testq   %rbx,   %rbx
        je      .L\pfx\()_rows_done

        /* ---- column blocks of 4 (j = 0, 4, 8, ...) ------------- */
        xorl    %eax,   %eax
.L\pfx\()_blk:
        cmpq    %r10,   %rax
        jae     .L\pfx\()_tail

        leaq    (%r12,%rax,8), %r15     /* r15 = Z[0][j]            */
        vxorpd  %ymm1,  %ymm1,  %ymm1   /* accumulator = 0          */
        xorl    %ebp,   %ebp            /* k = 0                    */
.L\pfx\()_k:
        cmpq    \r_reg, %rbp
        jge     .L\pfx\()_k_done
        vbroadcastsd (%r14,%rbp,8), %ymm0       /* ymm0 = Y[i][k]   */
        vmulpd  (%r15), %ymm0,  %ymm2   /* ymm2 = Y[i][k]*Z[k][j..] */
        vaddpd  %ymm2,  %ymm1,  %ymm1   /* acc += product           */
        leaq    (%r15,\q_reg,8), %r15   /* next row of Z            */
        incq    %rbp
        jmp     .L\pfx\()_k
.L\pfx\()_k_done:
        vmovupd %ymm1,  (%r13,%rax,8)   /* X[i][j..j+3] = acc       */
        addq    $4,     %rax
        jmp     .L\pfx\()_blk

        /* ---- remaining columns, one at a time ------------------ */
.L\pfx\()_tail:
        cmpq    \q_reg, %rax
        jge     .L\pfx\()_tail_done

        leaq    (%r12,%rax,8), %r15     /* r15 = Z[0][j]            */
        vxorpd  %xmm1,  %xmm1,  %xmm1   /* accumulator = 0          */
        xorl    %ebp,   %ebp            /* k = 0                    */
.L\pfx\()_tk:
        cmpq    \r_reg, %rbp
        jge     .L\pfx\()_tk_done
        vmovsd  (%r14,%rbp,8), %xmm0    /* xmm0 = Y[i][k]           */
        vmovsd  (%r15), %xmm2           /* xmm2 = Z[k][j]           */
        vmulsd  %xmm2,  %xmm0,  %xmm2
        vaddsd  %xmm2,  %xmm1,  %xmm1
        leaq    (%r15,\q_reg,8), %r15   /* next row of Z            */
        incq    %rbp
        jmp     .L\pfx\()_tk
.L\pfx\()_tk_done:
        vmovsd  %xmm1,  (%r13,%rax,8)   /* X[i][j] = acc            */
        incq    %rax
        jmp     .L\pfx\()_tail
.L\pfx\()_tail_done:

        leaq    (%r13,\q_reg,8), %r13   /* next row of X            */
        leaq    (%r14,\r_reg,8), %r14   /* next row of Y            */
        decq    %rbx
        jmp     .L\pfx\()_rows

.L\pfx\()_rows_done:
        .endm

/* =====================================================================
 * the function itself
 * ===================================================================== */
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* E = A * B :  X = E (%r9), Y = A (56(%rsp)), Z = B (64(%rsp))
           p = ni (%rdi), r = nk (%rdx), q = nj (%rsi)             */
        kern    e, %r9, 56(%rsp), 64(%rsp), %rdi, %rdx, %rsi

        /* F = C * D :  X = F (72(%rsp)), Y = C (80(%rsp)), Z = D (88(%rsp))
           p = nj (%rsi), r = nm (%r8), q = nl (%rcx)             */
        kern    f, 72(%rsp), 80(%rsp), 88(%rsp), %rsi, %r8, %rcx

        /* G = E * F :  X = G (96(%rsp)), Y = E (%r9), Z = F (72(%rsp))
           p = ni (%rdi), r = nj (%rsi), q = nl (%rcx)            */
        kern    g, 96(%rsp), %r9, 72(%rsp), %rdi, %rsi, %rcx

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        vzeroupper
        ret
        .size   mm3, .-mm3

        .section        .note.GNU-stack,"",@progbits
