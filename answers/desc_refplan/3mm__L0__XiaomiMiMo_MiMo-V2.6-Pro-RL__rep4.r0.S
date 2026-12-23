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
 * All matrices are row major: element (i,j) of a matrix with c columns is
 * at index i*c + j.  E and F are scratch, G is write only.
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
 * The sizes are kept in rdi/rsi/rdx/rcx/r8 and E in r9 for the whole
 * function.  Each of the three products uses the same kernel:
 *
 *   X (p x q) = 0 ; X += Y (p x r) * Z (r x q)
 *
 *   rbx = rows of X still left     r13 = row of X   (advances 8*q)
 *   rbp = inner index k            r14 = row of Y   (advances 8*r)
 *   rax = column index j           r15 = row of Z   (advances 8*q)
 *   r10 = q & ~3 (vector bound)    r12 = base of Z
 *   ymm0 = Y[i][k] broadcast, ymm1/xmm1 = temporaries.
 *
 * Only AVX is used (256-bit FP), no FMA and no AVX-512, so the order of
 * the floating point operations is exactly the one of the C code.
 */

        .text

/* =====================================================================
 * mmul  pfx, Xsrc, Ysrc, Zsrc, p_reg, r_reg, q_reg
 *
 *   p_reg : rows of X and Y
 *   r_reg : shared dimension
 *   q_reg : columns of X and Z
 *   Xsrc / Ysrc / Zsrc : initial pointers (register or memory operand)
 *
 * Preserves every register it uses except rax, r10, r12..r15, rbx, rbp,
 * rax/r10 are caller saved and rbx/rbp/r12..r15 are restored by mm3.
 * r13 is used as the running X row pointer, so Xsrc must be reloaded if
 * the matrix is needed again (mm3 reuses %r9 for E in the last product).
 * ===================================================================== */
        .macro  mmul pfx, Xsrc, Ysrc, Zsrc, p_reg, r_reg, q_reg

        movq    \Xsrc,  %r13            /* r13 = current row of X */
        movq    \Ysrc,  %r14            /* r14 = current row of Y */
        movq    \Zsrc,  %r12            /* r12 = base of Z         */
        movq    \p_reg, %rbx            /* rbx = rows left         */
        movq    \q_reg, %r10
        andq    $-4,    %r10            /* r10 = q & ~3            */

.L\pfx\()_row:
        testq   %rbx,   %rbx
        je      .L\pfx\()_rows_done
        movq    %r12,   %r15            /* r15 = row 0 of Z        */
        xorl    %ebp,   %ebp            /* k = 0                   */

        /* ---- X[i][*] = 0.0 ----------------------------------- */
        xorl    %eax,   %eax
        testq   %r10,   %r10
        je      .L\pfx\()_zero_tail
.L\pfx\()_zero_vec:
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vmovupd %ymm1,  (%r13,%rax,8)
        addq    $4,     %rax
        cmpq    %r10,   %rax
        jb      .L\pfx\()_zero_vec
.L\pfx\()_zero_tail:
        cmpq    \q_reg, %rax
        jge     .L\pfx\()_zero_done
        movq    $0,     (%r13,%rax,8)
        incq    %rax
        jmp     .L\pfx\()_zero_tail
.L\pfx\()_zero_done:

        /* ---- for k = 0 .. r-1 -------------------------------- */
.L\pfx\()_kloop:
        cmpq    \r_reg, %rbp
        jge     .L\pfx\()_kdone

        vbroadcastsd (%r14,%rbp,8), %ymm0       /* ymm0 = Y[i][k] */

        xorl    %eax,   %eax
        testq   %r10,   %r10
        je      .L\pfx\()_acc_tail
.L\pfx\()_acc_vec:
        vmulpd  (%r15,%rax,8), %ymm0, %ymm1     /* *Z[k][j]        */
        vaddpd  (%r13,%rax,8), %ymm1, %ymm1     /* +*X[i][j]       */
        vmovupd %ymm1,  (%r13,%rax,8)           /* store           */
        addq    $4,     %rax
        cmpq    %r10,   %rax
        jb      .L\pfx\()_acc_vec
.L\pfx\()_acc_tail:
        cmpq    \q_reg, %rax
        jge     .L\pfx\()_acc_done
        vmovsd  (%r15,%rax,8), %xmm1
        vmulsd  %xmm0,  %xmm1,  %xmm1
        vaddsd  (%r13,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1,  (%r13,%rax,8)
        incq    %rax
        jmp     .L\pfx\()_acc_tail
.L\pfx\()_acc_done:

        incq    %rbp
        leaq    (%r15,\q_reg,8), %r15           /* next row of Z   */
        jmp     .L\pfx\()_kloop
.L\pfx\()_kdone:

        leaq    (%r13,\q_reg,8), %r13           /* next row of X   */
        leaq    (%r14,\r_reg,8), %r14           /* next row of Y   */
        decq    %rbx
        jmp     .L\pfx\()_row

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

        /* E = A * B :  p = ni (%rdi), r = nk (%rdx), q = nj (%rsi) */
        mmul    e, %r9, 56(%rsp), 64(%rsp), %rdi, %rdx, %rsi

        /* F = C * D :  p = nj (%rsi), r = nm (%r8), q = nl (%rcx) */
        mmul    f, 72(%rsp), 80(%rsp), 88(%rsp), %rsi, %r8, %rcx

        /* G = E * F :  p = ni (%rdi), r = nj (%rsi), q = nl (%rcx) */
        mmul    g, %r9, 72(%rsp), 96(%rsp), %rdi, %rsi, %rcx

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
