/*
 * spmv - sparse matrix-vector multiply for CSR matrices.
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * for each row i:
 *     y[i] = sum_{k=rowptr[i]..rowptr[i+1]-1} val[k] * x[col[k]]
 *
 * GNU assembler, AT&T syntax, x86-64 System V. Uses only SSE2.
 *
 * Register usage:
 *   %r12 - remaining row count (nrows)
 *   %r13 - walking pointer into rowptr (points at rowptr[i+1])
 *   %r14 - col[] base
 *   %r15 - val[] base
 *   %rbx - x[] base
 *   %rdi - y[] write pointer
 *   %r10 - start index of current row
 *   %r11 - end index (exclusive) of current row
 *   %rax - running index k into col/val
 *   xmm0/xmm4 - product accumulators (two independent chains)
 */

    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4
spmv:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Spill arguments into callee-saved registers. */
    mov     %rdi, %r12              /* nrows                               */
    mov     %rdx, %r13              /* rowptr                              */
    mov     %rcx, %r14              /* col                                 */
    mov     %r8,  %r15              /* val                                 */
    mov     %r9,  %rbx              /* x                                   */
    mov     16(%rbp), %rdi          /* y (7th argument lives on the stack) */

    mov     (%r13), %r10            /* start = rowptr[0]                   */
    add     $8, %r13                /* r13 -> &rowptr[1]                   */

.Lrow_loop:
    mov     (%r13), %r11            /* end = rowptr[i+1]                   */
    add     $8, %r13                /* advance rowptr for next row         */
    xorpd   %xmm0, %xmm0            /* acc0 = 0.0                          */
    xorpd   %xmm4, %xmm4            /* acc1 = 0.0                          */
    mov     %r10, %rax              /* k = start                           */
    cmp     %r11, %rax
    jge     .Lreduce                /* empty row -> y[i] = 0.0             */

    /*---- main loop: 4 nonzeros per iteration, 2 independent chains ----*/
.Lquad:
    mov     %r11, %rcx
    sub     %rax, %rcx              /* remaining = end - k                 */
    cmp     $4, %rcx
    jl      .Ltail

    mov     (%r14,%rax,8), %rdx     /* c0 = col[k]                         */
    mov     8(%r14,%rax,8), %rcx    /* c1 = col[k+1]                       */
    mov     16(%r14,%rax,8), %rsi   /* c2 = col[k+2]                       */
    mov     24(%r14,%rax,8), %r8    /* c3 = col[k+3]                       */
    movupd  (%r15,%rax,8), %xmm1    /* {val[k],   val[k+1]}                */
    movupd  16(%r15,%rax,8), %xmm5  /* {val[k+2], val[k+3]}                */
    movsd   (%rbx,%rdx,8), %xmm2
    movhpd  (%rbx,%rcx,8), %xmm2    /* {x[c0], x[c1]}                      */
    movsd   (%rbx,%rsi,8), %xmm6
    movhpd  (%rbx,%r8,8), %xmm6     /* {x[c2], x[c3]}                      */
    mulpd   %xmm2, %xmm1            /* {v0*x0, v1*x1}                      */
    mulpd   %xmm6, %xmm5            /* {v2*x2, v3*x3}                      */
    addpd   %xmm1, %xmm0
    addpd   %xmm5, %xmm4
    add     $4, %rax
    jmp     .Lquad

    /*---- remainder: 1..3 nonzeros ----*/
.Ltail:
    cmp     %r11, %rax
    jge     .Lreduce
    mov     %r11, %rcx
    sub     %rax, %rcx              /* remaining (1..3)                    */
    cmp     $2, %rcx
    jl      .Lone

    /* two nonzeros */
    mov     (%r14,%rax,8), %rdx     /* c0                                  */
    mov     8(%r14,%rax,8), %rcx    /* c1                                  */
    movupd  (%r15,%rax,8), %xmm1    /* {v0, v1}                            */
    movsd   (%rbx,%rdx,8), %xmm2
    movhpd  (%rbx,%rcx,8), %xmm2    /* {x[c0], x[c1]}                      */
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    add     $2, %rax

.Lone:
    cmp     %r11, %rax
    jge     .Lreduce
    /* one nonzero */
    mov     (%r14,%rax,8), %rdx     /* c0                                  */
    movsd   (%r15,%rax,8), %xmm1
    mulsd   (%rbx,%rdx,8), %xmm1
    addsd   %xmm1, %xmm0

    /*---- horizontal reduction and store y[i] ----*/
.Lreduce:
    addpd   %xmm4, %xmm0            /* fold second accumulator             */
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1           /* broadcast high lane                 */
    addsd   %xmm1, %xmm0            /* sum of both lanes                   */
    movsd   %xmm0, (%rdi)
    add     $8, %rdi
    mov     %r11, %r10              /* next row starts at this end         */
    dec     %r12
    jnz     .Lrow_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   spmv, . - spmv
