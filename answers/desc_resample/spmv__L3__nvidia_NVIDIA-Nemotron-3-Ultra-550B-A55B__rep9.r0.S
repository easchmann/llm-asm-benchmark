/* Sparse matrix-vector multiplication (CSR format) */
.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Load the 7th argument (y) from the stack */
    mov     8(%rsp), %r10          /* r10 = y */

    /* Save callee-saved register we will use for column index */
    push    %r12

    /* rdi = nrows, move to rax for loop limit, clear rdi for row index */
    mov     %rdi, %rax             /* rax = nrows */
    xor     %rdi, %rdi             /* rdi = row index i = 0 */

    /* Registers now:
       rax = nrows (limit)
       rdi = i (row index)
       rdx = rowptr
       rcx = col
       r8  = val
       r9  = x
       r10 = y
       r11 = j (inner loop index)
       rsi = end (rowptr[i+1])
       r12 = column index (callee-saved)
    */

    test    %rax, %rax
    jle     .Lend

.Lrow_loop:
    /* Load row start and end pointers */
    mov     (%rdx, %rdi, 8), %r11      /* r11 = rowptr[i] (start) */
    mov     8(%rdx, %rdi, 8), %rsi     /* rsi = rowptr[i+1] (end) */

    xorpd   %xmm0, %xmm0               /* accumulator = 0.0 */

    cmp     %r11, %rsi
    je      .Lstore                    /* empty row */

.Linner_loop:
    /* First element */
    mov     (%rcx, %r11, 8), %r12      /* r12 = col[j] */
    movsd   (%r8, %r11, 8), %xmm1      /* xmm1 = val[j] */
    movsd   (%r9, %r12, 8), %xmm2      /* xmm2 = x[col[j]] */
    mulsd   %xmm2, %xmm1               /* xmm1 = val[j] * x[col[j]] */
    addsd   %xmm1, %xmm0               /* accumulator += ... */
    inc     %r11
    cmp     %r11, %rsi
    jge     .Lstore

    /* Second element */
    mov     (%rcx, %r11, 8), %r12      /* r12 = col[j] */
    movsd   (%r8, %r11, 8), %xmm1      /* xmm1 = val[j] */
    movsd   (%r9, %r12, 8), %xmm2      /* xmm2 = x[col[j]] */
    mulsd   %xmm2, %xmm1               /* xmm1 = val[j] * x[col[j]] */
    addsd   %xmm1, %xmm0               /* accumulator += ... */
    inc     %r11
    cmp     %r11, %rsi
    jl      .Linner_loop

.Lstore:
    movsd   %xmm0, (%r10, %rdi, 8)     /* y[i] = accumulator */
    inc     %rdi
    cmp     %rdi, %rax
    jl      .Lrow_loop

.Lend:
    pop     %r12
    ret

.size spmv, .-spmv
