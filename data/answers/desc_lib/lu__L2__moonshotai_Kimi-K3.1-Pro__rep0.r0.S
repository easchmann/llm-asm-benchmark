.text
.globl lu
.type lu, @function

lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* n */
    movq    %rsi, %r13              /* A */
    movq    %rdx, %r14              /* ipiv */
    movq    %r12, %rbp
    salq    $3, %rbp                /* row stride in bytes: 8*n */

    xorl    %ebx, %ebx              /* first singular pivot + 1, or 0 */
    xorl    %r15d, %r15d            /* k = 0 */

    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm7             /* low-lane absolute-value mask */

.Louter:
    cmpq    %r12, %r15
    jge     .Ldone

    /*
     * Find the pivot in column k.  r8 walks down the column, r9 holds
     * the selected row, and xmm0 holds its absolute pivot value.
     * A strict greater-than comparison preserves the smallest row on ties.
     */
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13,%rax,8), %r8      /* &A[k*n+k] */

    movsd   (%r8), %xmm0
    andpd   %xmm7, %xmm0
    movq    %r15, %r9               /* pivot row = k */
    movq    %r15, %rcx              /* current row = k */

.Lpivot_next:
    incq    %rcx
    cmpq    %r12, %rcx
    jge     .Lpivot_done
    addq    %rbp, %r8

    movsd   (%r8), %xmm1
    andpd   %xmm7, %xmm1
    ucomisd %xmm0, %xmm1            /* candidate versus current maximum */
    jbe     .Lpivot_next

    movapd  %xmm1, %xmm0
    movq    %rcx, %r9
    jmp     .Lpivot_next

.Lpivot_done:
    movq    %r9, (%r14,%r15,8)      /* ipiv[k] = pivot row */

    /* Form pointers to row k and the selected pivot row. */
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r10     /* row k */

    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r11     /* pivot row */

    cmpq    %r15, %r9
    je      .Lafter_swap

    /* Interchange the complete rows, including previously computed L. */
    xorl    %ecx, %ecx
.Lswap_loop:
    cmpq    %r12, %rcx
    jge     .Lafter_swap

    movsd   (%r10,%rcx,8), %xmm1
    movsd   (%r11,%rcx,8), %xmm2
    movsd   %xmm2, (%r10,%rcx,8)
    movsd   %xmm1, (%r11,%rcx,8)

    incq    %rcx
    jmp     .Lswap_loop

.Lafter_swap:
    movsd   (%r10,%r15,8), %xmm0    /* actual pivot, not its absolute value */
    pxor    %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lnonzero_pivot         /* unordered: do not classify as zero */
    je      .Lzero_pivot

.Lnonzero_pivot:
    leaq    1(%r15), %rax           /* i = k+1 */
    movq    %rax, %r9               /* first trailing column = k+1 */
    cmpq    %r12, %rax
    jge     .Lstep_done

    leaq    (%r10,%rbp), %r8        /* row i */

.Leliminate_row:
    /* L(i,k) = A(i,k) / U(k,k). */
    movsd   (%r8,%r15,8), %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, (%r8,%r15,8)

    movq    %r9, %rcx               /* j = k+1 */
    cmpq    %r12, %rcx
    jge     .Lrow_done

.Lupdate_columns:
    /* A(i,j) -= L(i,k) * U(k,j). */
    movsd   (%r10,%rcx,8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%r8,%rcx,8), %xmm4
    subsd   %xmm3, %xmm4
    movsd   %xmm4, (%r8,%rcx,8)

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lupdate_columns

.Lrow_done:
    incq    %rax
    addq    %rbp, %r8
    cmpq    %r12, %rax
    jl      .Leliminate_row
    jmp     .Lstep_done

.Lzero_pivot:
    testq   %rbx, %rbx
    jne     .Lstep_done
    leaq    1(%r15), %rbx           /* remember only the first zero pivot */

.Lstep_done:
    incq    %r15
    jmp     .Louter

.Ldone:
    movq    %rbx, %rax

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size lu, .-lu
.section .note.GNU-stack,"",@progbits
