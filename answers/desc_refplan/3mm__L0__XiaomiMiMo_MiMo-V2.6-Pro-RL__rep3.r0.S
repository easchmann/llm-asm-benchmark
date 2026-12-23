/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 *   E = A * B   (ni x nk) * (nk x nj) -> ni x nj
 *   F = C * D   (nj x nm) * (nm x nl) -> nj x nl
 *   G = E * F   (ni x nj) * (nj x nl) -> ni x nl
 *
 * All matrices are row-major.  Each product just accumulates
 *   X[i][j] += Y[i][k] * Z[k][j]   for k = 0 .. inner-1
 * over an already-cleared row, so one kernel serves all three products.
 *
 * Registers (System V):  rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
 * never change during the function; therefore every product can hand its
 * own (rows, inner, cols) to the kernel while the sizes stay put.
 *
 * Kernel register map (per plan):
 *   rbx = i (row),  rbp = k (inner),  rax = j (column)
 *   r13 = row i of X  (advances 8*cols)
 *   r14 = row i of Y  (advances 8*inner)
 *   r15 = row k of Z  (advances 8*cols),  r12 = base of Z
 *   r10 = cols & -4  (length of the SIMD part)
 *   ymm0 = broadcast of Y[i][k],  ymm1/ymm2 temporaries,  ymm6 = +0.0
 */

/* ------------------------------------------------------------------ *
 * PRODUCT p_amt r_amt q_amt x_src y_src z_src
 *   X (p x q, output)  =  Y (p x r)  *  Z (r x q)
 *   *_amt are registers holding the counts; x/y/z_src are the operands
 *   (register or stack memory) holding the base pointers.
 * ------------------------------------------------------------------ */
        .macro  PRODUCT p_amt, r_amt, q_amt, x_src, y_src, z_src
        movq    \x_src, %r13                    /* row i of X      */
        movq    \y_src, %r14                    /* row i of Y      */
        movq    \z_src, %r12                    /* base of Z       */
        movq    \q_amt, %r10
        andq    $-4, %r10                       /* SIMD part = q & -4 */
        xorq    %rbx, %rbx                      /* i = 0           */

1:      xorq    %rax, %rax                      /* j = 0           */
2:      cmpq    %r10, %rax
        jge     3f
        vmovupd %ymm6, (%r13,%rax,8)            /* clear 4 doubles */
        addq    $4, %rax
        jmp     2b
3:      cmpq    \q_amt, %rax
        jge     4f
        movq    $0, (%r13,%rax,8)               /* clear tail      */
        addq    $1, %rax
        jmp     3b

4:      movq    %r12, %r15                      /* row k of Z      */
        xorq    %rbp, %rbp                      /* k = 0           */
5:      cmpq    \r_amt, %rbp
        jge     9f                              /* row i finished  */
        vbroadcastsd (%r14,%rbp,8), %ymm0       /* Y[i][k]         */
        xorq    %rax, %rax
6:      cmpq    %r10, %rax
        jge     7f
        vmovupd (%r15,%rax,8), %ymm1            /* Z[k][j..j+3]    */
        vmulpd  %ymm0, %ymm1, %ymm2
        vaddpd  (%r13,%rax,8), %ymm2, %ymm1     /* X[i][j] += ...  */
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        jmp     6b
7:      cmpq    \q_amt, %rax
        jge     8f
        vmovsd  (%r15,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm2
        vaddsd  (%r13,%rax,8), %xmm2, %xmm1
        vmovsd  %xmm1, (%r13,%rax,8)
        addq    $1, %rax
        jmp     7b
8:      addq    $1, %rbp
        leaq    (%r15,\q_amt,8), %r15           /* next row of Z   */
        jmp     5b

9:      leaq    (%r13,\q_amt,8), %r13           /* next row of X   */
        leaq    (%r14,\r_amt,8), %r14           /* next row of Y   */
        addq    $1, %rbx
        cmpq    \p_amt, %rbx
        jl      1b
        .endm
/* ------------------------------------------------------------------ */

        .text
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* After the 6 pushes the stack arguments are:
             A = 56(%rsp), B = 64(%rsp), F = 72(%rsp),
             C = 80(%rsp), D = 88(%rsp), G = 96(%rsp) */

        vxorpd  %ymm6, %ymm6, %ymm6             /* +0.0 for row clearing */

        /* E = A * B : rows = ni, inner = nk, cols = nj                 */
        PRODUCT %rdi, %rdx, %rsi, %r9, 56(%rsp), 64(%rsp)

        /* F = C * D : rows = nj, inner = nm, cols = nl                 */
        PRODUCT %rsi, %r8, %rcx, 72(%rsp), 80(%rsp), 88(%rsp)

        /* G = E * F : rows = ni, inner = nj, cols = nl                 */
        PRODUCT %rdi, %rsi, %rcx, 96(%rsp), %r9, 72(%rsp)

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
