/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64: rdi=nrows rsi=ncols rdx=rowptr rcx=col r8=val r9=x
 *                 8(%rsp)=y          (ncols is not needed by the algorithm)
 *
 * CSR SpMV:  y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]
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

        /* register map after setup:
           rbx = rows left,  rdi = rowptr cursor, rcx = col base,
           r8 = val base,    r9 = x base,          r15 = y pointer,
           rax/rsi/rdx/r10..r14 = scratch,
           xmm0..xmm3 = four accumulators to break the add dependency chain */
        movq    %rdi, %rbx              /* nrows                            */
        movq    %rdx, %rdi              /* rowptr cursor                    */
        movq    48(%rsp), %r15          /* y  (5 pushes => 8 + 5*8 = 48)    */

        testq   %rbx, %rbx
        jle     .Ldone

        .p2align 4
.Lrow:
        movq    (%rdi), %rax            /* k0 = rowptr[i]                   */
        movq    8(%rdi), %rdx           /* k1 = rowptr[i+1]                 */
        addq    $16, %rdi               /* next row of rowptr               */
        subq    %rax, %rdx              /* count = k1 - k0                  */
        leaq    (%rcx,%rax,8), %r12     /* &col[k0]                         */
        leaq    (%r8,%rax,8), %r13      /* &val[k0]                         */

        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3

        testq   %rdx, %rdx
        jle     .Lstore                 /* empty row -> store 0.0           */

        movq    %rdx, %rsi
        shrq    $2, %rsi                /* nb    = count / 4                */
        andq    $3, %rdx                /* tail  = count % 4                */
        testq   %rsi, %rsi
        jz      .Ltail

        .p2align 4
.Lblk:                                  /* unrolled 4x, main loop           */
        movq    (%r12), %rax
        movsd   (%r13), %xmm4
        mulsd   (%r9,%rax,8), %xmm4     /* xmm4 = val * x[col]              */
        addsd   %xmm4, %xmm0

        movq    8(%r12), %rax
        movsd   8(%r13), %xmm5
        mulsd   (%r9,%rax,8), %xmm5
        addsd   %xmm5, %xmm1

        movq    16(%r12), %rax
        movsd   16(%r13), %xmm6
        mulsd   (%r9,%rax,8), %xmm6
        addsd   %xmm6, %xmm2

        movq    24(%r12), %rax
        movsd   24(%r13), %xmm7
        mulsd   (%r9,%rax,8), %xmm7
        addsd   %xmm7, %xmm3

        addq    $32, %r12
        addq    $32, %r13
        decq    %rsi
        jnz     .Lblk

.Ltail:
        testq   %rdx, %rdx
        jz      .Ljoin

        .p2align 4
.Ltailloop:                             /* remaining 0..3 entries           */
        movq    (%r12), %rax
        movsd   (%r13), %xmm4
        mulsd   (%r9,%rax,8), %xmm4
        addsd   %xmm4, %xmm0
        addq    $8, %r12
        addq    $8, %r13
        decq    %rdx
        jnz     .Ltailloop

.Ljoin:
        addsd   %xmm1, %xmm0
        addsd   %xmm2, %xmm0
        addsd   %xmm3, %xmm0

.Lstore:
        movsd   %xmm0, (%r15)           /* y[i] = s                         */
        addq    $8, %r15
        decq    %rbx
        jnz     .Lrow

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
