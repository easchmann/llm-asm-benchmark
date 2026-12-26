/*
 *  spmv -- y = M * x for a sparse matrix M in CSR format.
 *
 *  System V AMD64 arguments:
 *      rdi = nrows
 *      rsi = ncols        (not needed -> reused as the output pointer)
 *      rdx = rowptr       (nrows+1 longs)
 *      rcx = col          (nnz longs)
 *      r8  = val          (nnz doubles)
 *      r9  = x            (ncols doubles)
 *      8(%rsp) = y        (nrows doubles, output only)
 *
 *  Strategy: one pass over the rows.  Each row is evaluated as a dot
 *  product with an AVX2 vector stage (4 CSR entries per iteration, x is
 *  read with vpgatherqq) plus a scalar tail for the remaining 0..3
 *  entries.  No calls, no stack frame, no callee-saved registers are
 *  touched; only the nine volatile registers are used.
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        /* fetch the 7th argument (y) and turn rsi into the output walker */
        movq    8(%rsp), %rsi

        .p2align 4
.Lrow_loop:
        movq    (%rdx), %rax            /* k    = rowptr[i]                */
        movq    8(%rdx), %r10           /* kend = rowptr[i+1]              */
        vxorpd  %ymm5, %ymm5, %ymm5     /* row accumulator = 0.0           */

        movq    %r10, %r11
        subq    %rax, %r11              /* len = kend - k                  */
        jbe     .Lrow_done              /* len <= 0 -> y[i] = 0.0          */

        cmpq    $4, %r11
        jb      .Lscalar_loop           /* len < 4: tail handles everything */

        shrq    $2, %r11                /* number of vector iterations     */
        vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator              */

        .p2align 4
.Lvector_loop:
        vmovdqu  (%rcx,%rax,8), %ymm1   /* 4 column indices as int64       */
        vmovupd  (%r8,%rax,8), %ymm4    /* 4 values                        */
        vpcmpeqd %ymm3, %ymm3, %ymm3    /* mask = all ones (gather clears it) */
        vpgatherqq %ymm3, (%r9,%ymm1,8), %ymm2   /* 4 entries of x        */
        vmulpd   %ymm4, %ymm2, %ymm2    /* value * x                       */
        vaddpd   %ymm2, %ymm0, %ymm0    /* accumulate                      */
        addq     $4, %rax
        decq     %r11
        jnz      .Lvector_loop

        /* horizontal reduction of the vector accumulator */
        vextractf128 $1, %ymm0, %xmm6
        vaddpd   %xmm0, %xmm6, %xmm6
        vhaddpd  %xmm6, %xmm6, %xmm6    /* xmm6[0] = sum of the 4 lanes    */
        vaddsd   %xmm6, %xmm5, %xmm5

        .p2align 4
.Lscalar_loop:
        cmpq     %r10, %rax
        jae      .Lrow_done
        movq     (%rcx,%rax,8), %r11    /* col[k]                          */
        vmovsd   (%r8,%rax,8), %xmm6    /* val[k]                          */
        vmulsd   (%r9,%r11,8), %xmm6, %xmm6   /* val[k] * x[col[k]]        */
        vaddsd   %xmm6, %xmm5, %xmm5
        incq     %rax
        jmp      .Lscalar_loop

        .p2align 4
.Lrow_done:
        vmovsd   %xmm5, (%rsi)          /* y[i] = row sum                  */
        addq     $8, %rsi               /* y   += 1                        */
        addq     $8, %rdx               /* rowptr += 1                     */
        decq     %rdi                   /* --rows_left                     */
        jnz      .Lrow_loop

        vzeroupper
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
