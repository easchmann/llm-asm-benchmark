/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col, const double *val,
 *           const double *x, double *y)
 *
 * System V AMD64 (Linux) argument registers:
 *   rdi = nrows     rsi = ncols (unused)   rdx = rowptr
 *   rcx = col       r8  = val              r9  = x
 *   8(%rsp) = y
 *
 * CSR:  y[i] = sum_{k=rowptr[i] .. rowptr[i+1]-1}  val[k] * x[col[k]]
 *
 * Two rows are reduced at once (round robin) so that two independent
 * accumulation chains are in flight at the same time; this hides most of
 * the latency of the indirect x[] access.  Each row is nevertheless summed
 * in exactly its natural left-to-right order (plain mul+add, no FMA, no
 * reassociation), so the result is bit identical to a naive scalar
 * implementation and rows may be empty (they produce 0.0).
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        pushq   %r12

        movq    %rdi, %r12              /* r12 = rows remaining             */
        movq    24(%rsp), %rdi          /* rdi = y                          */
        movq    %rdx, %rax              /* rax = p  (walks rowptr)          */
        movq    %r8,  %rdx              /* rdx = val                        */
        movq    %r9,  %r8               /* r8  = x                          */
        /* rcx = col,  rsi = scratch (col[k])
           rbx = k_h,  r9 = e_h,  r10 = k_t,  r11 = e_t
           xmm0 = sum of head row,  xmm1 = sum of tail row                  */

        .p2align 4
.Lpair_test:
        cmpq    $2, %r12                /* fewer than 2 rows left?          */
        jl      .Lrest

.Lpair:
        movq    (%rax), %rbx            /* k_h = rowptr[i]                  */
        movq    8(%rax), %r9            /* e_h = rowptr[i+1]                */
        movq    %r9, %r10               /* k_t = rowptr[i+1]                */
        movq    16(%rax), %r11          /* e_t = rowptr[i+2]                */
        vxorpd  %xmm0, %xmm0, %xmm0     /* s_h = 0                          */
        vxorpd  %xmm1, %xmm1, %xmm1     /* s_t = 0                          */

        .p2align 4
.Linter:
        cmpq    %rbx, %r9               /* head row finished?               */
        jle     .Lhead_done
        movq    (%rcx,%rbx,8), %rsi     /* c = col[k_h]                     */
        vmovsd  (%rdx,%rbx,8), %xmm2    /* t = val[k_h]                     */
        vmulsd  (%r8,%rsi,8), %xmm2, %xmm2      /* t = t * x[c]             */
        vaddsd  %xmm2, %xmm0, %xmm0     /* s_h += t                         */
        incq    %rbx

        cmpq    %r10, %r11              /* tail row finished?               */
        jle     .Ltail_done
        movq    (%rcx,%r10,8), %rsi
        vmovsd  (%rdx,%r10,8), %xmm2
        vmulsd  (%r8,%rsi,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        incq    %r10
        jmp     .Linter

        .p2align 4
.Lhead_done:                            /* y[i] = s_h, finish tail row      */
        vmovsd  %xmm0, (%rdi)
.Ltail_only:
        cmpq    %r10, %r11
        jle     .Ltail_store
        movq    (%rcx,%r10,8), %rsi
        vmovsd  (%rdx,%r10,8), %xmm2
        vmulsd  (%r8,%rsi,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        incq    %r10
        jmp     .Ltail_only
.Ltail_store:
        vmovsd  %xmm1, 8(%rdi)          /* y[i+1] = s_t                     */
        jmp     .Ladvance

        .p2align 4
.Ltail_done:                            /* y[i+1] = s_t, finish head row    */
        vmovsd  %xmm1, 8(%rdi)
.Lhead_only:
        cmpq    %rbx, %r9
        jle     .Lhead_store
        movq    (%rcx,%rbx,8), %rsi
        vmovsd  (%rdx,%rbx,8), %xmm2
        vmulsd  (%r8,%rsi,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rbx
        jmp     .Lhead_only
.Lhead_store:
        vmovsd  %xmm0, (%rdi)           /* y[i] = s_h                       */

.Ladvance:
        addq    $16, %rax               /* p  += 2 rows                     */
        addq    $16, %rdi               /* y  += 2 rows                     */
        subq    $2, %r12
        jmp     .Lpair_test

        .p2align 4
.Lrest:                                 /* 0 or 1 rows left                 */
        testq   %r12, %r12
        jle     .Ldone
        movq    (%rax), %rbx            /* k_h = rowptr[i]                  */
        movq    8(%rax), %r9            /* e_h = rowptr[i+1]                */
        vxorpd  %xmm0, %xmm0, %xmm0
.Lsingle:
        cmpq    %rbx, %r9
        jle     .Lsingle_store
        movq    (%rcx,%rbx,8), %rsi
        vmovsd  (%rdx,%rbx,8), %xmm2
        vmulsd  (%r8,%rsi,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        incq    %rbx
        jmp     .Lsingle
.Lsingle_store:
        vmovsd  %xmm0, (%rdi)

.Ldone:
        popq    %r12
        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
