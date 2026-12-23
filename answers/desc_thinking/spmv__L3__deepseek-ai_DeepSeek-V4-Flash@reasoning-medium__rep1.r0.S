/* spmv: y = A * x, where A is an nrows x ncols sparse matrix in CSR format.
   Implementation uses scalar SSE2 operations for simplicity and correctness. */

    .text
    .globl  spmv
spmv:
    /* System V calling convention:
       rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
       r8  = val,   r9  = x,     stack at 8(%rsp) = y           */

    movq    8(%rsp), %r10           /* r10 = y pointer            */

    /* Preserve callee-saved registers we will use */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12

    movq    %rcx, %rbx              /* rbx = col                  */
    movq    %r8,  %rbp              /* rbp = val                  */
    movq    %r9,  %r12              /* r12 = x                    */

    xorl    %r11d, %r11d            /* i = 0                      */

    /* Outer loop over rows */
.Louter:
    cmpq    %rdi, %r11
    jge     .Lend                   /* if (i >= nrows) exit      */

    /* load rowptr[i] and rowptr[i+1] */
    movq    (%rdx, %r11, 8), %rax   /* rowstart                  */
    movq    8(%rdx, %r11, 8), %rsi  /* rowend                    */

    xorpd   %xmm0, %xmm0            /* sum = 0.0                 */
    movq    %rax, %rcx              /* k = rowstart              */

    /* Inner loop over nonzeros in row i */
.Linner:
    cmpq    %rsi, %rcx
    jge     .Lstore                 /* if (k >= rowend) break    */

    movq    (%rbx,%rcx,8), %rax     /* col[k]                    */
    movsd   (%rbp,%rcx,8), %xmm1    /* val[k]                    */
    mulsd   (%r12,%rax,8), %xmm1    /* val[k] * x[col[k]]        */
    addsd   %xmm1, %xmm0            /* sum += ...                */

    incq    %rcx                    /* k++                       */
    jmp     .Linner

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)    /* y[i] = sum                */
    incq    %r11                    /* i++                       */
    jmp     .Louter

.Lend:
    /* Restore callee-saved registers */
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
