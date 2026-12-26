/*
 * spmv() -- y = A * x,  A given in CSR format
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * System V AMD64 ABI:
 *   nrows : %rdi     ncols : %rsi     rowptr : %rdx     col : %rcx
 *   val   : %r8      x     : %r9      y      : 8(%rsp) (7th argument)
 *
 * col, val, rowptr and x are only read, y is only written once per row.
 * No function is called and no stack frame beyond the pushes is used.
 *
 * Inner loop: 4 non-zeros at a time into a 4-lane YMM accumulator.  The
 * x[col[k]] elements are loaded scalar and packed into the vector
 * (vunpcklpd + vinsertf128), the val[] elements with one 32-byte unaligned
 * load.  The remaining len & 3 entries (and all rows of length < 4) are
 * handled by a scalar tail that accumulates in %xmm3.  The current AVX2
 * gather instruction is not used: it is micro-coded / slow on all existing
 * cores, and the AT&T operand order for it is assembler-dependent.
 *
 * Everything below uses only SSE2 / AVX / AVX2 encodings; no AVX-512.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 4
spmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* 5*8 = 40 bytes pushed: y is now at 48(%rsp) */

        movq    %rdx, %r13              /* r13 = rowptr            */
        movq    %rcx, %r14              /* r14 = col               */
        movq    %r8,  %r15              /* r15 = val               */
        movq    %r9,  %r12              /* r12 = x                 */
        movq    48(%rsp), %rbx          /* rbx = &y[i] (walking)   */

        testq   %rdi, %rdi
        jle     .Ldone

/* ---------------- row loop: %rdi = rows still to do ---------------- */
        .p2align 4
.Lrow:
        movq    (%r13), %r10            /* k0 = rowptr[i]          */
        movq    8(%r13), %rax           /* k1 = rowptr[i+1]        */
        subq    %r10, %rax              /* len = k1 - k0           */

        vxorpd  %ymm0, %ymm0, %ymm0     /* 4-lane accumulator      */
        vxorpd  %xmm3, %xmm3, %xmm3     /* scalar tail accumulator */

        testq   %rax, %rax
        jle     .Lreduce                /* empty row -> y[i] = +0.0 */

        leaq    (%r14, %r10, 8), %rcx   /* &col[k0]                */
        leaq    (%r15, %r10, 8), %r8    /* &val[k0]                */

        movq    %rax, %r9
        andq    $3, %r9                 /* tail count = len & 3    */
        shrq    $2, %rax                /* vector count = len >> 2 */
        jz      .Ltail_enter

        .p2align 4
.Lvec:
        movq    (%rcx), %rsi            /* col[k+0] */
        movq    8(%rcx), %rdx           /* col[k+1] */
        movq    16(%rcx), %r10          /* col[k+2] */
        movq    24(%rcx), %r11          /* col[k+3] */

        vmovsd  (%r12, %rsi, 8), %xmm1
        vmovsd  (%r12, %rdx, 8), %xmm2
        vunpcklpd %xmm2, %xmm1, %xmm1           /* [x0, x1, 0, 0] */

        vmovsd  (%r12, %r10, 8), %xmm2
        vmovsd  (%r12, %r11, 8), %xmm4
        vunpcklpd %xmm4, %xmm2, %xmm2           /* [x2, x3, 0, 0] */

        vinsertf128 $1, %xmm2, %ymm1, %ymm1     /* [x0 x1 x2 x3]  */

        vmovupd (%r8), %ymm4            /* 4 values, unaligned     */
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0

        addq    $32, %rcx               /* 4 * sizeof(long)        */
        addq    $32, %r8                /* 4 * sizeof(double)      */
        decq    %rax
        jnz     .Lvec

/* ---------------- scalar tail: 0..3 entries ---------------- */
.Ltail_enter:
        testq   %r9, %r9
        jz      .Lreduce

.Ltail:
        movq    (%rcx), %r11            /* col[k]                  */
        vmovsd  (%r12, %r11, 8), %xmm5  /* x[col[k]]               */
        vmulsd  (%r8), %xmm5, %xmm5     /* * val[k]                */
        vaddsd  %xmm5, %xmm3, %xmm3

        addq    $8, %rcx
        addq    $8, %r8
        decq    %r9
        jnz     .Ltail

/* ---------------- horizontal reduce and store ---------------- */
.Lreduce:
        vextractf128 $1, %ymm0, %xmm1   /* lanes 2,3               */
        vaddpd  %xmm1, %xmm0, %xmm0     /* [s0+s2, s1+s3]          */
        vhaddpd %xmm0, %xmm0, %xmm0     /* lane 0 = sum of 4 lanes */
        vaddsd  %xmm3, %xmm0, %xmm0     /* + scalar tail sum       */
        vmovsd  %xmm0, (%rbx)           /* y[i]                    */

        addq    $8, %r13                /* rowptr++                */
        addq    $8, %rbx                /* y++                     */
        decq    %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
