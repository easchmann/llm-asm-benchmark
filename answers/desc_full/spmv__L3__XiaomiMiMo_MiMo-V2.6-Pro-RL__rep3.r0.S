/* spmv:  y = A * x   with A in CSR format  (System V AMD64 ABI)
 *
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col, const double *val,
 *           const double *x, double *y);
 *
 * Args:   rdi = nrows
 *         rsi = ncols
 *         rdx = rowptr
 *         rcx = col
 *          r8 = val
 *          r9 = x
 *         8(%rsp) = y
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %rbx              /* rbx = rowptr          */
        movq    %rcx, %rbp              /* rbp = col             */
        movq    %r8,  %r12              /* r12 = val             */
        movq    %r9,  %r13              /* r13 = x               */
        movq    56(%rsp), %r14          /* r14 = y (arg 7)       */

        xorq    %r15, %r15              /* r15 = i = 0           */

        .p2align 4
.Lrow:
        cmpq    %rdi, %r15              /* i >= nrows ?          */
        jge     .Ldone

        movq    (%rbx,%r15,8), %rsi     /* rsi = k = rowptr[i]   */
        movq    8(%rbx,%r15,8), %rdx    /* rdx = end = rowptr[i+1] */
        movq    %rdx, %rax
        subq    %rsi, %rax              /* rax = count = end - k */

        pxor    %xmm5, %xmm5            /* sum accumulator = 0   */
        testq   %rax, %rax
        jz      .Lstore                 /* empty row -> y[i]=0   */

        /* ---- handle count % 4 in a scalar loop ---- */
        movq    %rax, %rcx
        andq    $3, %rcx
        jz      .Lblock
        .p2align 4
.Lhead:
        movq    (%rbp,%rsi,8), %r8
        movsd   (%r12,%rsi,8), %xmm6
        mulsd   (%r13,%r8,8), %xmm6
        addsd   %xmm6, %xmm5
        incq    %rsi
        decq    %rcx
        jnz     .Lhead

        /* ---- main loop: 4 elements per iteration, 4 accumulators ---- */
.Lblock:
        cmpq    %rdx, %rsi
        jge     .Lstore                 /* nothing left at all   */

        pxor    %xmm0, %xmm0
        pxor    %xmm1, %xmm1
        pxor    %xmm2, %xmm2
        pxor    %xmm3, %xmm3

        .p2align 4
.Lrest:
        cmpq    %rdx, %rsi
        jge     .Lsum

        movq    (%rbp,%rsi,8), %rcx
        movsd   (%r12,%rsi,8), %xmm4
        mulsd   (%r13,%rcx,8), %xmm4
        addsd   %xmm4, %xmm0

        movq    8(%rbp,%rsi,8), %rcx
        movsd   8(%r12,%rsi,8), %xmm4
        mulsd   (%r13,%rcx,8), %xmm4
        addsd   %xmm4, %xmm1

        movq    16(%rbp,%rsi,8), %rcx
        movsd   16(%r12,%rsi,8), %xmm4
        mulsd   (%r13,%rcx,8), %xmm4
        addsd   %xmm4, %xmm2

        movq    24(%rbp,%rsi,8), %rcx
        movsd   24(%r12,%rsi,8), %xmm4
        mulsd   (%r13,%rcx,8), %xmm4
        addsd   %xmm4, %xmm3

        addq    $4, %rsi
        jmp     .Lrest

.Lsum:
        addsd   %xmm1, %xmm0
        addsd   %xmm3, %xmm2
        addsd   %xmm2, %xmm0
        addsd   %xmm0, %xmm5

.Lstore:
        movsd   %xmm5, (%r14,%r15,8)    /* y[i] = sum            */
        incq    %r15
        jmp     .Lrow

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
