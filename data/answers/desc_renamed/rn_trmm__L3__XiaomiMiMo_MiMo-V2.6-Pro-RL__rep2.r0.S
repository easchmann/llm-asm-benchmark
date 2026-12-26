/*
 *    void tri_left_apply(double *X, long cols,
 *                        const double *L, double factor, long dim);
 *
 *    X := factor * (L^T) * X, in place.
 *
 *    L : dim x dim, column-major, unit lower triangular
 *        (only entries with row > col are used; diagonal = 1; rest ignored)
 *    X : dim x cols, column-major, overwritten
 *
 *    SysV: rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim
 *
 *    per output row i, column j:
 *        s = X(i,j) + sum_{k=i+1}^{dim-1} L(k,i) * X(k,j)
 *        X(i,j) = factor * s
 *
 *    Only SSE2 / AVX / AVX2 instructions are used (no FMA, no AVX-512).
 */

        .text
        .globl  tri_left_apply
        .type   tri_left_apply, @function
        .p2align 4
tri_left_apply:
        cfi_startproc

        testq   %rsi, %rsi              /* cols > 0 (defensive)        */
        jle     .Ldone
        testq   %rcx, %rcx              /* dim  > 0 (defensive)        */
        jle     .Ldone

        movq    %rdi, %r8               /* r8 = &X(0,0) = current X(i) */

/* ---------- for every column of X -------------------------------- */
.Lcol_loop:
        movq    %rcx, %r10              /* rows left in this column    */
        leaq    8(%rdx), %rdi           /* &L(1,0): L segment of row 0 */

/* ---------- for every row i in this column ----------------------- */
        .p2align 4
.Lrow_loop:
        movq    %rdi, %r9               /* L walk pointer              */
        leaq    8(%r8), %rax            /* X walk pointer: &X(i+1,j)   */
        movq    %r10, %r11
        decq    %r11                    /* n = dim - i - 1             */

        vmovsd  (%r8), %xmm7            /* s = X(i,j)  (unit diagonal) */
        vxorpd  %ymm1, %ymm1, %ymm1     /* acc0                        */
        vxorpd  %ymm2, %ymm2, %ymm2     /* acc1                        */

        cmpq    $8, %r11
        jb      .Ltail4

        .p2align 4
.Lvec8:                                 /* 8 elements / iteration      */
        vmovupd (%r9),  %ymm3
        vmovupd (%rax), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm3
        vaddpd  %ymm1, %ymm3, %ymm1
        vmovupd 32(%r9),  %ymm5
        vmovupd 32(%rax), %ymm6
        vmulpd  %ymm5, %ymm6, %ymm5
        vaddpd  %ymm2, %ymm5, %ymm2
        addq    $64, %r9
        addq    $64, %rax
        subq    $8, %r11
        cmpq    $8, %r11
        jae     .Lvec8

.Ltail4:                                /* 4 elements, if any          */
        cmpq    $4, %r11
        jb      .Ltail1
        vmovupd (%r9),  %ymm3
        vmovupd (%rax), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm3
        vaddpd  %ymm1, %ymm3, %ymm1
        addq    $32, %r9
        addq    $32, %rax
        subq    $4, %r11

.Ltail1:                                /* scalar remainder (< 4)      */
        testq   %r11, %r11
        jz      .Lsum
.Lscalar:
        vmovsd  (%r9),  %xmm3
        vmulsd  (%rax), %xmm3, %xmm3
        vaddsd  %xmm7,  %xmm3, %xmm7
        addq    $8, %r9
        addq    $8, %rax
        decq    %r11
        jnz     .Lscalar

.Lsum:                                  /* tail installation           */
        vaddpd  %ymm2, %ymm1, %ymm1     /* 8 partial sums -> 4         */
        vextractf128 $1, %ymm1, %xmm2   /* high 2 doubles              */
        vaddpd  %xmm2, %xmm1, %xmm1     /* 2 partial sums              */
        vhaddpd %xmm1, %xmm1, %xmm2     /* reduce to one sum           */
        vaddsd  %xmm2, %xmm7, %xmm7     /* add diagonal + scalar tail  */
        vmulsd  %xmm0, %xmm7, %xmm7     /* *= factor                   */
        vmovsd  %xmm7, (%r8)            /* write result, all reads done*/

        leaq    8(%rdi, %rcx, 8), %rdi  /* next row: L segment +(dim+1)*/
        addq    $8, %r8                 /* next element of the column  */
        decq    %r10
        jnz     .Lrow_loop

        decq    %rsi                    /* next column                 */
        jnz     .Lcol_loop

.Ldone:
        vzeroupper                      /* avoid AVX/SSE penalties     */
        ret
        cfi_endproc
        .size   tri_left_apply, .-tri_left_apply

        .section .note.GNU-stack,"",@progbits
