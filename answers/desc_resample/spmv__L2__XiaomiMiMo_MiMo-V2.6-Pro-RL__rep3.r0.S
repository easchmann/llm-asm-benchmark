/*  void spmv(long nrows, long ncols,
 *            const long *rowptr, const long *col,
 *            const double *val, const double *x, double *y)
 *
 *  y = M*x, M in CSR format.
 *  System V AMD64 ABI:
 *    rdi=nrows, rsi=ncols(unused), rdx=rowptr, rcx=col,
 *    r8=val, r9=x, y=8(%rsp) on entry (16(%rsp) after push)
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        movq    16(%rsp), %r11          /* r11 = y                        */
        leaq    (%rdx,%rdi,8), %rsi     /* rsi = rowptr + 8*nrows (loop end) */

        /* ----- row loop ------------------------------------------------ */

.Lrow_loop:
        movq    (%rdx), %r10            /* start = rowptr[i]              */
        movq    8(%rdx), %rdi           /* end   = rowptr[i+1]            */
        addq    $8, %rdx
        subq    %r10, %rdi              /* nnz in this row                */
        leaq    (%rcx,%r10,8), %rax     /* &col[start]                    */
        leaq    (%r8,%r10,8), %r10      /* &val[start]                    */

        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator 0           */
        vxorpd  %ymm1, %ymm1, %ymm1     /* vector accumulator 1           */
        vxorpd  %xmm9, %xmm9, %xmm9     /* scalar tail accumulator        */

        cmpq    $8, %rdi
        jl      .Lrem4

        .p2align 4
.Lvec8:                                 /* 8 nonzeros per iteration       */
        vmovdqu (%rax), %ymm2           /* 4 column indices               */
        vmovdqu 32(%rax), %ymm3         /* 4 more column indices          */
        vmovupd (%r10), %ymm4           /* 4 values                       */
        vmovupd 32(%r10), %ymm5         /* 4 more values                  */

        vpcmpeqd %ymm6, %ymm6, %ymm6    /* all-ones gather mask           */
        vgatherqpd %ymm6, (%r9,%ymm2,8), %ymm7
        vpcmpeqd %ymm6, %ymm6, %ymm6
        vgatherqpd %ymm6, (%r9,%ymm3,8), %ymm8

        vfmadd231pd %ymm4, %ymm7, %ymm0 /* acc0 += val * x[col]           */
        vfmadd231pd %ymm5, %ymm8, %ymm1 /* acc1 += val * x[col]           */

        addq    $64, %rax
        addq    $64, %r10
        subq    $8, %rdi
        cmpq    $8, %rdi
        jge     .Lvec8

.Lrem4:                                 /* possible 4-wide remainder      */
        cmpq    $4, %rdi
        jl      .Ltail
        vmovdqu (%rax), %ymm2
        vmovupd (%r10), %ymm4
        vpcmpeqd %ymm6, %ymm6, %ymm6
        vgatherqpd %ymm6, (%r9,%ymm2,8), %ymm7
        vfmadd231pd %ymm4, %ymm7, %ymm0
        addq    $32, %rax
        addq    $32, %r10
        subq    $4, %rdi

.Ltail:                                 /* 0..3 remaining nonzeros        */
        testq   %rdi, %rdi
        jz      .Lrow_done
.Ltail_loop:
        movq    (%rax), %rbx            /* column index                   */
        vmovsd  (%r10), %xmm2           /* value                          */
        vmovsd  (%r9,%rbx,8), %xmm3     /* x[col[k]]                      */
        vfmadd231sd %xmm2, %xmm3, %xmm9 /* tail += value * x[col[k]]      */
        addq    $8, %rax
        addq    $8, %r10
        decq    %rdi
        jnz     .Ltail_loop

.Lrow_done:                             /* horizontal sum -> y[i]         */
        vaddpd  %ymm1, %ymm0, %ymm0     /* combine accumulators           */
        vhaddpd %ymm0, %ymm0, %ymm0     /* [a+b, a+b, c+d, c+d]           */
        vextractf128 $1, %ymm0, %xmm2   /* [c+d, c+d]                     */
        vaddsd  %xmm2, %xmm0, %xmm0     /* (a+b) + (c+d)                  */
        vaddsd  %xmm9, %xmm0, %xmm0     /* + scalar tail                  */
        vmovsd  %xmm0, (%r11)
        addq    $8, %r11

        cmpq    %rsi, %rdx
        jb      .Lrow_loop

        vzeroupper
        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
