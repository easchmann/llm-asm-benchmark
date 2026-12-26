/*
 *  spmv : y = M*x   (CSR sparse matrix - dense vector product)
 *
 *  System V AMD64 ABI arguments:
 *      rdi        = nrows
 *      rsi        = ncols
 *      rdx        = rowptr   (nrows+1 longs)
 *      rcx        = col      (nnz longs)
 *      r8         = val      (nnz doubles)
 *      r9         = x        (ncols doubles)
 *      8(%rsp)    = y        (nrows doubles, output only)
 *
 *  Algorithm:  for row i,
 *          y[i] = sum( val[k] * x[col[k]] ),  rowptr[i] <= k < rowptr[i+1]
 *
 *  The nonzeros of a row are processed in groups of four: the four column
 *  indices are loaded one after the other (they are consecutive in memory),
 *  then the four x-elements are fetched scalar-wise (this keeps loads
 *  independent and lets the processor overlap several cache misses), packed
 *  into a YMM register, multiplied by four values read with one 32-byte load
 *  from val[] and accumulated with one packed add.
 *  Left-over elements (< 4) are summed scalar-wise into another accumulator.
 *  No function is called and only SSE2/AVX/AVX2 instructions are used.
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        .byte   0xf3, 0x0f, 0x1e, 0xfa      /* endbr64 (raw encoding, CET) */

        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    40(%rsp), %r13              /* r13 = y                        */
        movq    %rdx, %r12                  /* r12 = rowptr (current row)      */

        /*
         *  rdi  = rows left (counter)
         *  rcx  = col base, r8 = val base, r9 = x base
         *  r10  = &col[k],  rbx = &val[k]
         *  rax  = nnz left for the current row
         *  r11, rsi, rdx, r14 = column index temporaries
         *  ymm4 = packed partial sums, xmm6 = scalar tail sum
         */
        .p2align 4
.Lrow:
        movq    (%r12), %rax                /* start = rowptr[i]               */
        movq    8(%r12), %r11               /* end   = rowptr[i+1]             */
        addq    $8, %r12                    /* next row                        */
        subq    %rax, %r11                  /* nnz = end - start               */
        jle     .Lempty                     /* empty row                       */

        leaq    (%rcx,%rax,8), %r10         /* r10 = &col[start]               */
        leaq    (%r8,%rax,8), %rbx          /* rbx = &val[start]               */
        movq    %r11, %rax                  /* rax = nnz                       */

        vxorpd  %ymm4, %ymm4, %ymm4         /* clear packed accumulator        */
        vxorpd  %xmm6, %xmm6, %xmm6         /* clear scalar tail accumulator   */

        cmpq    $4, %rax
        jb      .Ltail

        .p2align 4
.Lloop4:
        movq    (%r10), %r11
        movq    8(%r10), %rsi
        movq    16(%r10), %rdx
        movq    24(%r10), %r14

        vmovsd  (%r9,%r11,8), %xmm0         /* x[col[k+0]]                     */
        vmovsd  (%r9,%rsi,8), %xmm1         /* x[col[k+1]]                     */
        vmovsd  (%r9,%rdx,8), %xmm2         /* x[col[k+2]]                     */
        vmovsd  (%r9,%r14,8), %xmm3         /* x[col[k+3]]                     */

        vunpcklpd %xmm1, %xmm0, %xmm0       /* [x0,x1]                         */
        vunpcklpd %xmm3, %xmm2, %xmm2       /* [x2,x3]                         */
        vinsertf128 $1, %xmm2, %ymm0, %ymm0 /* [x0,x1,x2,x3]                   */
        vmovupd (%rbx), %ymm5               /* [v0,v1,v2,v3]                   */
        vmulpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4

        addq    $32, %r10
        addq    $32, %rbx
        subq    $4, %rax
        cmpq    $4, %rax
        jae     .Lloop4

.Ltail:
        testq   %rax, %rax
        jle     .Lsum

.Lloop1:
        movq    (%r10), %r11
        vmovsd  (%r9,%r11,8), %xmm0         /* x[col[k]]                       */
        vmulsd  (%rbx), %xmm0, %xmm0        /* * val[k]                        */
        vaddsd  %xmm0, %xmm6, %xmm6
        addq    $8, %r10
        addq    $8, %rbx
        decq    %rax
        jnz     .Lloop1

.Lsum:
        /* horizontal sum of the four lanes of ymm4, plus the scalar tail */
        vextractf128 $1, %ymm4, %xmm0       /* xmm0 = [s2,s3]                  */
        vaddpd   %xmm4, %xmm0, %xmm0        /* xmm0 = [s0+s2, s1+s3]           */
        vunpcklpd %xmm0, %xmm0, %xmm1       /* [s0+s2, s0+s2]                  */
        vunpckhpd %xmm0, %xmm0, %xmm0       /* [s1+s3, s1+s3]                  */
        vaddsd   %xmm0, %xmm1, %xmm1        /* total of the lanes              */
        vaddsd   %xmm6, %xmm1, %xmm1        /* + scalar tail                   */
        vmovsd   %xmm1, (%r13)              /* y[i] = sum                      */
        addq     $8, %r13
        decq     %rdi
        jg       .Lrow
        jmp      .Ldone

.Lempty:
        vxorpd  %xmm0, %xmm0, %xmm0
        vmovsd  %xmm0, (%r13)               /* y[i] = 0.0                      */
        addq    $8, %r13
        decq    %rdi
        jg      .Lrow

.Ldone:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
