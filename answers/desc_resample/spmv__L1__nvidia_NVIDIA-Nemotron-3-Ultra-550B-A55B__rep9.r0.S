/* Sparse matrix-vector multiplication (CSR) */
/* void spmv(long nrows, long ncols, const long *rowptr, const long *col, */
/*           const double *val, const double *x, double *y) */

.section .text
.global spmv
.type spmv, @function
spmv:
    /* Arguments:
     *   RDI = nrows
     *   RSI = ncols
     *   RDX = rowptr
     *   RCX = col
     *   R8  = val
     *   R9  = x
     *   8(%rsp) = y
     */
    mov     8(%rsp), %r10          # y
    xor     %r11, %r11             # i = 0
.L_loop_rows:
    cmp     %rdi, %r11
    jge     .L_done
    mov     (%rdx, %r11, 8), %rax  # start = rowptr[i]
    mov     8(%rdx, %r11, 8), %rbx # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0           # accumulator = 0.0
.L_loop_inner:
    cmp     %rax, %rbx
    jle     .L_store
    movsd   (%r8, %rax, 8), %xmm1  # val[k]
    mov     (%rcx, %rax, 8), %rsi  # col[k]
    movsd   (%r9, %rsi, 8), %xmm2  # x[col[k]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rax
    jmp     .L_loop_inner
.L_store:
    movsd   %xmm0, (%r10, %r11, 8) # y[i] = accumulator
    inc     %r11
    jmp     .L_loop_rows
.L_done:
    ret
.size spmv, .-spmv
