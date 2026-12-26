    .text
    .globl lu
    .type lu, @function

/* 
   long lu(long n, double *A, long *ipiv)
   - n: number of rows/columns (rdi)
   - A: pointer to matrix (rsi) 
   - ipiv: pointer to pivot array (rdx)
   Returns info (rax)
*/

lu:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp

    movq    %rdi, -24(%rbp)     /* save n */
    movq    %rsi, -16(%rbp)     /* save A */
    movq    %rdx, -8(%rbp)      /* save ipiv */
    xorl    %eax, %eax          /* info = 0 */
    movl    %eax, %r15d         /* info in r15d */

    xorq    %r12, %r12          /* k = 0 - this is fine, it's saved */
.Lloop_k:
    movq    -24(%rbp), %rax
    cmpq    %rax, %r12
    jge     .Lreturn_info

    /* Find pivot: max |A[i][k]| for i >= k */
    movq    -16(%rbp), %rbx     /* A base - saved */
    movq    -24(%rbp), %rcx     /* n - caller-saved, ok */
    movq    %r12, %rdx          /* k - caller-saved, ok */
    movq    %r12, %r13          /* p = k - saved */
    movq    %r12, %rax
    imulq   %rcx, %rax
    addq    %rdx, %rax
    movsd   (%rbx,%rax,8), %xmm0
    andpd   .Labs_mask(%rip), %xmm0   /* abs value */
    movapd  %xmm0, %xmm1        /* max_abs */

    leaq    1(%r12), %rax       /* i = k+1 - caller-saved */
.Lfind_pivot:
    cmpq    -24(%rbp), %rax
    jge     .Lpivot_found

    movq    %rax, %rdx
    imulq   %rcx, %rdx
    addq    %r12, %rdx
    movsd   (%rbx,%rdx,8), %xmm0
    andpd   .Labs_mask(%rip), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lnext_i

    movsd   %xmm0, %xmm1
    movq    %rax, %r13          /* p = i - saved, ok */
.Lnext_i:
    incq    %rax
    jmp     .Lfind_pivot
.Lpivot_found:

    /* ipiv[k] = p */
    movq    -8(%rbp), %rax
    movq    %r13, (%rax,%r12,8)

    /* Check if A[p][k] != 0 */
    movq    %r13, %rdx
    imulq   %rcx, %rdx
    addq    %r12, %rdx
    movsd   (%rbx,%rdx,8), %xmm0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jz      .Lzero_pivot

    /* Swap rows k and p */
    cmpq    %r12, %r13
    je      .Lno_swap
    xorq    %rdx, %rdx          /* j = 0 */
.Lswap_loop:
    movq    %r12, %rax
    imulq   %rcx, %rax
    addq    %rdx, %rax
    movsd   (%rbx,%rax,8), %xmm0
    movq    %r13, %rsi
    imulq   %rcx, %rsi
    addq    %rdx, %rsi
    movsd   (%rbx,%rsi,8), %xmm1
    movsd   %xmm1, (%rbx,%rax,8)
    movsd   %xmm0, (%rbx,%rsi,8)
    incq    %rdx
    cmpq    %rcx, %rdx
    jl      .Lswap_loop
.Lno_swap:

    /* Divide rows k+1..n-1 by A[k][k] */
    movq    %r12, %rax
    imulq   %rcx, %rax
    addq    %r12, %rax
    movsd   (%rbx,%rax,8), %xmm0   /* pivot element */
    leaq    1(%r12), %rax          /* i = k+1 */
.Ldiv_loop:
    cmpq    %rcx, %rax
    jge     .Lupdate

    movq    %rax, %rdx
    imulq   %rcx, %rdx
    addq    %r12, %rdx
    movsd   (%rbx,%rdx,8), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx,%rdx,8)
    incq    %rax
    jmp     .Ldiv_loop
.Lupdate:

    /* Update trailing submatrix */
    leaq    1(%r12), %r14          /* i = k+1 - saved, ok */
.Louter_update:
    cmpq    %rcx, %r14
    jge     .Lnext_k

    /* row i */
    movq    %r14, %rax
    imulq   %rcx, %rax
    addq    %r12, %rax
    movsd   (%rbx,%rax,8), %xmm0   /* A[i][k] */

    leaq    1(%r12), %rdx          /* j = k+1 */
.Linner_update:
    cmpq    %rcx, %rdx
    jge     .Linner_done

    /* A[i][j] = A[i][j] - A[i][k]*A[k][j] */
    movq    %r14, %rax
    imulq   %rcx, %rax
    addq    %rdx, %rax
    movsd   (%rbx,%rax,8), %xmm1

    movq    %r12, %rsi
    imulq   %rcx, %rsi
    addq    %rdx, %rsi
    movsd   (%rbx,%rsi,8), %xmm2

    mulsd   %xmm0, %xmm2
    subsd   %xmm2, %xmm1
    movsd   %xmm1, (%rbx,%rax,8)

    incq    %rdx
    jmp     .Linner_update
.Linner_done:
    incq    %r14
    jmp     .Louter_update

.Lzero_pivot:
    /* if info == 0, set info = k+1 */
    testl   %r15d, %r15d
    jnz     .Lnext_k
    leal    1(%r12), %r15d

.Lnext_k:
    incq    %r12
    jmp     .Lloop_k

.Lreturn_info:
    movl    %r15d, %eax
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 16
.Labs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
    .text
.Lend:
    .size lu, .Lend - lu
