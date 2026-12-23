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

    movq    %rdi, %r12              /* r12 = n */
    movq    %rsi, %r13              /* r13 = A */
    movq    %rdx, %r14              /* r14 = ipiv */
    xorl    %r15d, %r15d            /* r15 = k */
    xorl    %ebx, %ebx              /* first singular column + 1, or 0 */

    /* xmm4 = 0x7fffffffffffffff, used to compute absolute values. */
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm4

.Lcolumn_loop:
    cmpq    %r12, %r15
    jge     .Ldone

    /* r9 = address of row k; r11 = row stride in bytes. */
    movq    %r15, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r9
    movq    %r12, %r11
    shlq    $3, %r11

    /* Initialize the pivot search with row k. */
    movsd   (%r9,%r15,8), %xmm0
    andpd   %xmm4, %xmm0            /* xmm0 = current maximum */
    movq    %r15, %rbp              /* rbp = pivot row */

    leaq    1(%r15), %r8            /* r8 = i = k + 1 */
    leaq    (%r9,%r15,8), %r10
    addq    %r11, %r10              /* address of A[k+1,k] */

    cmpq    %r12, %r8
    jge     .Lsearch_done

.Lsearch_loop:
    movsd   (%r10), %xmm1
    andpd   %xmm4, %xmm1
    ucomisd %xmm0, %xmm1
    ja      .Lnew_pivot             /* strictly greater: preserve ties */

.Lsearch_next:
    incq    %r8
    addq    %r11, %r10
    cmpq    %r12, %r8
    jl      .Lsearch_loop
    jmp     .Lsearch_done

.Lnew_pivot:
    movapd  %xmm1, %xmm0
    movq    %r8, %rbp
    jmp     .Lsearch_next

.Lsearch_done:
    movq    %rbp, (%r14,%r15,8)      /* ipiv[k] = pivot row */

    cmpq    %r15, %rbp
    je      .Lafter_swap

    /* Swap complete rows k and rbp. */
    movq    %rbp, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r8       /* r8 = pivot row address */
    xorl    %ecx, %ecx

.Lswap_loop:
    movq    (%r9,%rcx,8), %rax
    movq    (%r8,%rcx,8), %rdx
    movq    %rdx, (%r9,%rcx,8)
    movq    %rax, (%r8,%rcx,8)
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lswap_loop

.Lafter_swap:
    /* Reload the actual pivot after the possible row interchange. */
    movsd   (%r9,%r15,8), %xmm0

    /* Test for either +0.0 or -0.0 without a floating-point comparison. */
    movq    %xmm0, %rax
    shlq    $1, %rax
    testq   %rax, %rax
    jz      .Lsingular

    /* Eliminate rows k+1 through n-1. */
    leaq    1(%r15), %r8            /* i */
    cmpq    %r12, %r8
    jge     .Lnext_step

    leaq    (%r9,%r11), %rsi        /* address of row k+1 */

.Lupdate_row:
    movsd   (%rsi,%r15,8), %xmm1
    divsd   %xmm0, %xmm1            /* multiplier = A[i,k] / pivot */
    movsd   %xmm1, (%rsi,%r15,8)

    leaq    1(%r15), %rdx           /* j = k + 1 */
    cmpq    %r12, %rdx
    jge     .Lrow_finished

.Lupdate_columns:
    movsd   (%r9,%rdx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   (%rsi,%rdx,8), %xmm3
    subsd   %xmm2, %xmm3
    movsd   %xmm3, (%rsi,%rdx,8)

    incq    %rdx
    cmpq    %r12, %rdx
    jl      .Lupdate_columns

.Lrow_finished:
    addq    %r11, %rsi              /* next row */
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lupdate_row
    jmp     .Lnext_step

.Lsingular:
    testq   %rbx, %rbx
    jne     .Lnext_step
    leaq    1(%r15), %rbx           /* return k+1 for first zero pivot */

.Lnext_step:
    incq    %r15
    jmp     .Lcolumn_loop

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
