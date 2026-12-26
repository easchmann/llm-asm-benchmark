/*
 * y = M * x, with the sparse matrix M given in CSR format.
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * System V AMD64 argument mapping:
 *   rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
 *   r8  = val     r9  = x       [rsp+8] = y  (7th argument, on the stack)
 *
 * ncols is not needed by the CSR traversal (a row is fully described by
 * rowptr/col/val), so it is simply ignored.  All sizes are runtime values.
 * y is written for every row, including empty ones (y[i] = 0).
 * Only SSE2/AVX arithmetic is used (no FMA, no AVX-512).
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        push    %rbp                    /* save callee-saved registers        */
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r15              /* rows still to process              */
        mov     %rdx, %r12              /* walking pointer into rowptr        */
        mov     %rcx, %rbx              /* col[] base                         */
        mov     %r8,  %r13              /* val[] base                         */
        mov     %r9,  %r14              /* x[] base                           */
        mov     56(%rsp), %rbp          /* y[] base (arg 7: [rsp+8] + 6 pushes) */

        test    %r15, %r15
        je      .Ldone

.Louter:                                /* ============ row loop ============ */
        mov     (%r12), %r8             /* rowptr[i]   (first nonzero index)   */
        mov     8(%r12), %r10           /* rowptr[i+1] (row end, exclusive)   */
        add     $8, %r12
        lea     (%rbx,%r8,8), %rax      /* walk col[k] (index * sizeof(long)) */
        lea     (%r13,%r8,8), %r9       /* walk val[k] (index * sizeof(double)) */

        mov     %r10, %rcx
        sub     %r8,  %rcx              /* nnz = rowptr[i+1] - rowptr[i]      */
        jns     .Lnnz_ok
        xor     %ecx, %ecx              /* defensive: empty row               */
.Lnnz_ok:
        vpxor   %xmm0, %xmm0, %xmm0     /* 4 independent accumulation chains  */
        vpxor   %xmm1, %xmm1, %xmm1     /* (breaks the mul+add dependency)    */
        vpxor   %xmm2, %xmm2, %xmm2
        vpxor   %xmm3, %xmm3, %xmm3
        mov     %rcx, %rdx
        and     $3, %rdx                /* leftover element count (0..3)      */
        shr     $2, %rcx                /* number of full groups of 4         */
        test    %rcx, %rcx
        je      .Ltail

.Lbody:                                 /* ---- 4 nonzeros per iteration ---- */
        mov     (%rax), %r10            /* c0 = col[k]                        */
        mov     8(%rax), %r11           /* c1 = col[k+1]                      */
        mov     16(%rax), %r8           /* c2 = col[k+2]                      */
        mov     24(%rax), %rsi          /* c3 = col[k+3]                      */
        vmovsd  (%r9),  %xmm4           /* v0 = val[k]                        */
        vmovsd  8(%r9),  %xmm5
        vmovsd  16(%r9), %xmm6
        vmovsd  24(%r9), %xmm7
        vmulsd  (%r14,%r10,8), %xmm4, %xmm4   /* v0 * x[c0]                   */
        vmulsd  (%r14,%r11,8), %xmm5, %xmm5   /* v1 * x[c1]                   */
        vmulsd  (%r14,%r8,8),  %xmm6, %xmm6   /* v2 * x[c2]                   */
        vmulsd  (%r14,%rsi,8), %xmm7, %xmm7   /* v3 * x[c3]                   */
        vaddsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm1, %xmm1
        vaddsd  %xmm6, %xmm2, %xmm2
        vaddsd  %xmm7, %xmm3, %xmm3
        add     $32, %rax               /* advance col and val pointers       */
        add     $32, %r9
        dec     %rcx
        jnz     .Lbody

.Ltail:                                 /* ---- remaining 0..3 nonzeros ----- */
        test    %rdx, %rdx
        je      .Lstore
.Lone:
        mov     (%rax), %r10
        vmovsd  (%r9), %xmm4
        vmulsd  (%r14,%r10,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        add     $8, %rax
        add     $8, %r9
        dec     %rdx
        jnz     .Lone

.Lstore:                                /* y[i] = sum of this row             */
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbp)
        add     $8, %rbp

        dec     %r15
        jnz     .Louter

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
