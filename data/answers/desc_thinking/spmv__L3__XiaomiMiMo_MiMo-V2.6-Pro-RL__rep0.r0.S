/* spmv: y = A * x   for a matrix in CSR format (x86-64, System V, SSE2).
 *
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col, const double *val,
 *           const double *x, double *y);
 *
 * Register usage:
 *   %rdi = nrows (count)        %rsi = ncols (unused after entry)
 *   %rdx = rowptr               %rcx = col        (base, kept constant)
 *   %r8  = val                  %r9  = x          (bases, kept constant)
 *   stack arg 7 = y is loaded into %r13
 *   %r12 = &rowptr[i]           %r13 = &y[i]      %r14 = rows left
 *   %rsi = current nz index j   %rax = end index of current row
 *   %r11 = remaining nnz in row %r10 = col index scratch
 *   %xmm0 = accumulator, %xmm1 = val, %xmm2 = x[col]
 *
 * The nonzeros of each row are accumulated strictly in increasing j order,
 * exactly like the straightforward C loop
 *     for (j=rowptr[i]; j<rowptr[i+1]; ++j) acc += val[j]*x[col[j]];
 */
    .text

    /* one nonzero element at offset OFF from j: acc += val[j+OFF] * x[col[j+OFF]] */
    .macro  ELT OFF
    movq    \OFF(%rcx,%rsi,8), %r10      /* c = col[j+OFF] */
    movsd   \OFF(%r8,%rsi,8), %xmm1      /* v = val[j+OFF] */
    movsd   (%r9,%r10,8), %xmm2          /* v *= x[c]      */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0                 /* acc += ...     */
    .endm

    .globl  spmv
    .type   spmv, @function
    .align  16
spmv:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    32(%rsp), %r13               /* r13 = y  (7th arg on stack) */
    movq    %rdx, %r12                   /* r12 = rowptr                */
    movq    %rdi, %r14                   /* r14 = nrows (counter)       */
    testq   %r14, %r14
    jz      .Ldone

    .align  16
.Lrow:
    movq    (%r12), %rsi                 /* j = rowptr[i]                */
    movq    8(%r12), %rax                /* e = rowptr[i+1]              */
    movq    %rax, %r11
    subq    %rsi, %r11                   /* len = e - j                  */
    jle     .Lzero                       /* empty row => y[i] = 0        */

    xorps   %xmm0, %xmm0                 /* acc = 0.0                    */

    /* main loop: 4 elements per iteration (in-order accumulation) */
    cmpq    $4, %r11
    jb      .Llt4
    .align  16
.Lloop4:
    ELT 0
    ELT 8
    ELT 16
    ELT 24
    addq    $4, %rsi
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Lloop4

.Llt4:                                  /* 1..3 elements left */
    cmpq    $2, %r11
    jb      .Llt2
    ELT 0
    ELT 8
    addq    $2, %rsi
    subq    $2, %r11

.Llt2:                                  /* 0 or 1 element left */
    testq   %r11, %r11
    jz      .Lstore
    ELT 0

.Lstore:
    movsd   %xmm0, (%r13)                /* y[i] = acc */
    addq    $8, %r13
    addq    $8, %r12
    decq    %r14
    jnz     .Lrow

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.Lzero:
    xorps   %xmm0, %xmm0
    jmp     .Lstore

    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
