/*
 * long cholesky(long n, double *A);
 *
 * In-place Cholesky factorisation A = L * L^T of the n x n symmetric matrix
 * stored row-major in A (element (i,j) is A[i*n + j]).  Only the lower
 * triangle, i >= j, is ever read.
 *
 * On success:  A[i*n + j] = L[i][j] for i >= j (L lower triangular, positive
 * diagonal), the strict upper triangle is left untouched, and 0 is returned.
 *
 * If A is not positive definite:  k + 1 is returned, where k is the smallest
 * index such that the leading (k+1) x (k+1) principal submatrix is not
 * positive definite.  The matrix is then only partly overwritten.
 *
 * ABI: System V AMD64, n in %rdi, A in %rsi, result in %rax.
 *
 * Register usage:
 *   %rdi   = n                        %r8   = pointer to row j (A + j*stride)
 *   %rsi   = A base                   %r9   = column index j
 *   %r10   = row stride (8*n bytes)   %r11  = 8*j
 *   %r12   = pointer to row i         %r13  = remaining row counter
 *   %rax   = dot p pointer            %rdx  = dot q pointer
 *   %rcx   = dot element count
 *   xmm8/xmm9/xmm10/xmm12 are temporaries (xmm12 holds L[j][j] in row loop)
 * %r12, %r13 are callee saved and restored.  Nothing is called.
 */

        .text

        /* ------------------------------------------------------------
         * DOTUM:  S = sum_{k=0}^{rcx-1} p[k]*q[k], p in %rax, q in %rdx
         * Result (scalar double) in %xmm9.  Clobbers %rax,%rdx,%rcx,
         * ymm1..ymm5, %xmm6, %xmm7.  Handles count == 0 and any tail.
         * ------------------------------------------------------------ */
        .macro  DOTUM
        vxorpd  %xmm9, %xmm9, %xmm9            /* result = 0            */
        testq   %rcx, %rcx
        jz      9f
        vxorpd  %ymm1, %ymm1, %ymm1            /* acc0                  */
        vxorpd  %ymm2, %ymm2, %ymm2            /* acc1                  */
        vxorpd  %xmm7, %xmm7, %xmm7            /* scalar tail acc       */
        cmpq    $8, %rcx
        jb      2f
1:                                              /* 8 doubles per round   */
        vmovupd (%rax), %ymm3
        vmovupd 32(%rax), %ymm4
        vmulpd  (%rdx), %ymm3, %ymm3
        vmulpd  32(%rdx), %ymm4, %ymm4
        vaddpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm2, %ymm2
        addq    $64, %rax
        addq    $64, %rdx
        subq    $8, %rcx
        cmpq    $8, %rcx
        jae     1b
2:                                              /* rcx = 0..7 left       */
        cmpq    $4, %rcx
        jb      3f
        vmovupd (%rax), %ymm3                   /* 4 doubles             */
        vmulpd  (%rdx), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $32, %rax
        addq    $32, %rdx
        subq    $4, %rcx
3:                                              /* rcx = 0..3 left       */
        testq   %rcx, %rcx
        jz      4f
5:                                              /* scalar tail loop      */
        vmovsd  (%rax), %xmm6
        vmulsd  (%rdx), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jnz     5b
4:                                              /* horizontal reduction  */
        vaddpd  %ymm2, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm1            /* xmm1 = [b0, b1]       */
        vhaddpd %xmm1, %xmm1, %xmm3            /* xmm3[0] = b0 + b1     */
        vaddsd  %xmm3, %xmm7, %xmm9
9:
        .endm

        .p2align    4
        .globl      cholesky
        .type       cholesky, @function
cholesky:
        pushq   %r12
        pushq   %r13

        cmpq    $1, %rdi                        /* n >= 1 per contract   */
        jl      .Ldone

        movq    %rdi, %r10
        shlq    $3, %r10                        /* stride = 8*n bytes    */
        movq    %rsi, %r8                       /* %r8 -> row j          */
        xorq    %r9, %r9                        /* j = 0                 */

        .p2align 4
.Lcol:
        movq    %r9, %r11
        shlq    $3, %r11                        /* %r11 = 8*j            */
        vmovsd  (%r8,%r11), %xmm8               /* d = A[j][j]           */

        movq    %r8, %rax                       /* p = &L[j][0]          */
        movq    %r8, %rdx                       /* q = &L[j][0]          */
        movq    %r9, %rcx                       /* j terms               */
        DOTUM                                   /* xmm9 = sum L[j][k]^2  */

        vsubsd  %xmm9, %xmm8, %xmm10            /* pivot d               */
        vxorpd  %xmm11, %xmm11, %xmm11          /* +0.0                  */
        vcomisd %xmm11, %xmm10
        jbe     .Lfail                          /* d <= 0 or NaN         */

        vsqrtsd %xmm10, %xmm10, %xmm12          /* L[j][j] = sqrt(d)     */
        vmovsd  %xmm12, (%r8,%r11)              /* store diagonal        */

        /* ---- rank-1 update of column j for rows i = j+1 .. n-1 ---- */
        movq    %rdi, %r13
        subq    %r9, %r13
        decq    %r13                            /* n - j - 1 rows        */
        jz      .Ladvance

        leaq    (%r8,%r10), %r12                /* %r12 -> row j+1       */
        .p2align 4
.Lrow:
        movq    %r12, %rax                       /* p = &L[i][0]         */
        movq    %r8, %rdx                        /* q = &L[j][0]         */
        movq    %r9, %rcx                        /* j terms              */
        DOTUM                                    /* xmm9 = sum L[i][k]*L[j][k] */

        vmovsd  (%r12,%r11), %xmm8               /* s = A[i][j]          */
        vsubsd  %xmm9, %xmm8, %xmm10             /* s - dot              */
        vdivsd  %xmm12, %xmm10, %xmm10           /* / L[j][j]            */
        vmovsd  %xmm10, (%r12,%r11)              /* store L[i][j]        */

        addq    %r10, %r12                       /* next row             */
        decq    %r13
        jnz     .Lrow

.Ladvance:
        addq    %r10, %r8                        /* row j -> row j+1     */
        incq    %r9
        cmpq    %rdi, %r9
        jb      .Lcol

.Ldone:
        xorl    %eax, %eax
        jmp     .Lexit

.Lfail:                                         /* not PD at step j     */
        leaq    1(%r9), %rax                     /* return j + 1         */

.Lexit:
        vzeroupper
        popq    %r13
        popq    %r12
        ret

        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
