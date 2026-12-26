/* spmv.s - Sparse matrix-vector multiply (CSR format) */
#include <sys/asm.h>

.section .text
.align 16
.globl spmv
.type spmv, @function

spmv:
    /* Load the 7th argument (y) from stack into r10 */
    mov 8(%rsp), %r10

    /* rdi = nrows (row counter) */
    /* rdx = rowptr (advances by 8 each row) */
    /* r10 = y (advances by 8 each row) */

.row_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    mov (%rdx), %rax          /* k = rowptr[i] */
    mov 8(%rdx), %rsi         /* end = rowptr[i+1] */

    /* Initialize sum = 0.0 */
    vxorpd %xmm0, %xmm0, %xmm0

    /* Check if row is empty */
    cmp %rsi, %rax
    jge .store_sum

.inner_loop:
    /* r11 = col[k] */
    mov (%rcx, %rax, 8), %r11

    /* xmm1 = val[k] */
    vmovsd (%r8, %rax, 8), %xmm1

    /* xmm1 *= x[col[k]] */
    vmulsd (%r9, %r11, 8), %xmm1, %xmm1

    /* sum += product */
    vaddsd %xmm1, %xmm0, %xmm0

    /* k++ */
    inc %rax
    cmp %rsi, %rax
    jl .inner_loop

.store_sum:
    /* Store sum to y[i] */
    vmovsd %xmm0, (%r10)

    /* Advance to next row */
    add $8, %rdx
    add $8, %r10
    dec %rdi
    jnz .row_loop

    ret

.size spmv, .-spmv
