/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col, const double *val,
 *           const double *x, double *y);
 *
 * y = A * x for a CSR sparse matrix A (rowptr has nrows+1 entries).
 *
 * System V AMD64 ABI:
 *   rdi = ncols?? no:  rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,  r9 = x,  16(%rbp) = y   (7th argument, on the stack)
 *
 * Register allocation (steady state):
 *   rdi = number of rows still to process
 *   rdx = pointer to rowptr[i]                (advanced by 8 each row)
 *   rcx = col base, r8 = val base, r9 = x base
 *   r12 = write pointer into y
 *   r13 = walking pointer into col, r14 = walking pointer into val
 *   xmm0/xmm1 = vector accumulators, xmm6 = scalar tail accumulator
 *   rax, rbx, rsi, r10, r11, r15 = scratch
 *
 * Only SSE2 is used, so the code runs on every x86-64 machine.
 */

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbp                    # frame pointer (for the 7th argument)
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    16(%rbp), %r12          # y (output)
        testq   %rdi, %rdi
        jle     .Lreturn

        .p2align 4
.Lrow:
        movq    (%rdx), %rax            # kstart = rowptr[i]
        addq    $8, %rdx                # rdx -> &rowptr[i+1]
        movq    (%rdx), %rbx            # kend  = rowptr[i+1]
        subq    %rax, %rbx              # n = kend - kstart
        jle     .Lempty                 # empty (or bogus) row -> y = 0

        leaq    (%rcx,%rax,8), %r13     # pcol = &col[kstart]
        leaq    (%r8,%rax,8), %r14      # pval = &val[kstart]

        cmpq    $4, %rbx
        jb      .Lsmall                 # 1..3 nonzeros

        /* ----- rows with at least 4 nonzeros: 4-wide unrolled loop ----- */
        movq    %rbx, %rsi
        shrq    $2, %rsi                # number of 4-element groups
        andq    $3, %rbx                # tail count (0..3)
        xorpd   %xmm0, %xmm0
        xorpd   %xmm1, %xmm1
        xorpd   %xmm6, %xmm6

        .p2align 4
.Lunroll4:
        movq    (%r13), %rax            # 4 column indices
        movq    8(%r13), %r10
        movq    16(%r13), %r11
        movq    24(%r13), %r15
        movsd   (%r9,%rax,8), %xmm2     # x entries
        movhpd  (%r9,%r10,8), %xmm2
        movsd   (%r9,%r11,8), %xmm3
        movhpd  (%r9,%r15,8), %xmm3
        movupd  (%r14), %xmm4           # 2+2 matrix values
        movupd  16(%r14), %xmm5
        mulpd   %xmm4, %xmm2
        mulpd   %xmm5, %xmm3
        addpd   %xmm2, %xmm0
        addpd   %xmm3, %xmm1
        addq    $32, %r13
        addq    $32, %r14
        decq    %rsi
        jnz     .Lunroll4

        testq   %rbx, %rbx
        je      .Lreduce

        .p2align 4
.Ltail:                                 # remaining 1..3 nonzeros of this row
        movq    (%r13), %rax
        movsd   (%r14), %xmm7
        mulsd   (%r9,%rax,8), %xmm7
        addsd   %xmm7, %xmm6
        addq    $8, %r13
        addq    $8, %r14
        decq    %rbx
        jnz     .Ltail

.Lreduce:                               # horizontal reduction
        addsd   %xmm6, %xmm0            # scalar tail into low half
        addpd   %xmm1, %xmm0            # combine both packed accumulators
        movapd  %xmm0, %xmm2
        unpckhpd %xmm2, %xmm2
        addsd   %xmm2, %xmm0
        movsd   %xmm0, (%r12)           # y[i] = sum
        addq    $8, %r12
        decq    %rdi
        jnz     .Lrow
        jmp     .Lreturn

        .p2align 4
.Lsmall:                                 # 1..3 nonzeros (resolved inline)
        xorpd   %xmm0, %xmm0
        movq    (%r13), %rax
        movsd   (%r14), %xmm1
        mulsd   (%r9,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        decq    %rbx
        jz      .Lstore
        movq    8(%r13), %rax
        movsd   8(%r14), %xmm1
        mulsd   (%r9,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        decq    %rbx
        jz      .Lstore
        movq    16(%r13), %rax
        movsd   16(%r14), %xmm1
        mulsd   (%r9,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
.Lstore:
        movsd   %xmm0, (%r12)
        addq    $8, %r12
        decq    %rdi
        jnz     .Lrow
        jmp     .Lreturn

.Lempty:
        xorpd   %xmm0, %xmm0
        movsd   %xmm0, (%r12)           # y[i] = 0.0
        addq    $8, %r12
        decq    %rdi
        jnz     .Lrow

.Lreturn:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
