/* cholesky.S - Cholesky factorization, x86-64 System V, GNU AS AT&T syntax */
    .text
    .globl cholesky
    .type  cholesky, @function

/* long cholesky(long n, double *A)
 * rdi = n, rsi = A (row-major n x n)
 * Registers:
 *   rbx = A base        (callee-saved)
 *   rbp = pointer to row j               (callee-saved)
 *   r12 = n              (callee-saved)
 *   r13 = j              (callee-saved)
 *   r14 = pointer to row i               (callee-saved)
 *   r15 = inner i-loop counter           (callee-saved)
 *   r9  = 8*n bytes
 *   rax/rcx/rdx/rsi = scratch pointers
 *   xmm0 = d (pivot sqrt), xmm1 = s, xmm2/xmm3 = scratch
 */
cholesky:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rsi, %rbx                 /* A */
    mov  %rdi, %r12                 /* n */
    mov  %r12, %r9
    shl  $3, %r9                    /* r9 = 8*n (bytes per row) */

    xor  %r13d, %r13d               /* j = 0 */
    mov  %rbx, %rbp                 /* rbp = A + j*n doubles */

.Louter:
    /* d = A[j*n + j] */
    movsd (%rbp,%r13,8), %xmm0

    /* for (k = 0; k < j; k++) d -= A[j*n+k] * A[j*n+k]; */
    mov  %rbp, %rcx                 /* &A[j*n + 0] */
    lea  (%rbp,%r13,8), %rsi        /* end = &A[j*n + j] */
.Ldk:
    cmp  %rsi, %rcx
    jae  .Ldk_end
    movsd (%rcx), %xmm2
    mulsd %xmm2, %xmm2
    subsd %xmm2, %xmm0
    add  $8, %rcx
    jmp  .Ldk
.Ldk_end:

    /* if (!(d > 0.0)) return j + 1; */
    xorps %xmm1, %xmm1              /* 0.0 */
    comisd %xmm1, %xmm0             /* compare d with 0.0 */
    ja   .Ldpos                     /* d > 0.0 ?
                                        (unordered/NaN also falls through) */
    lea  1(%r13), %rax              /* return j + 1 */
    jmp  .Lret

.Ldpos:
    /* d = sqrt(d); A[j*n + j] = d; */
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%rbp,%r13,8)

    /* for (i = j+1; i < n; i++) { ... } */
    mov  %r12, %r15
    sub  %r13, %r15
    dec  %r15                       /* count = n - j - 1 */
    jle  .Lnext_j                   /* none left */

    lea  (%rbp,%r9), %r14           /* r14 = &A[(j+1)*n + 0] */

.Liloop:
    /* s = A[i*n + j] */
    movsd (%r14,%r13,8), %xmm1

    /* for (k = 0; k < j; k++) s -= A[i*n+k] * A[j*n+k]; */
    mov  %rbp, %rcx                 /* &A[j*n + k] */
    lea  (%rbp,%r13,8), %rsi        /* end = &A[j*n + j] */
    mov  %r14, %rdx                 /* &A[i*n + k] */
.Lsk:
    cmp  %rsi, %rcx
    jae  .Lsk_end
    movsd (%rdx), %xmm3             /* A[i*n+k] */
    mulsd (%rcx), %xmm3             /* * A[j*n+k] */
    subsd %xmm3, %xmm1
    add  $8, %rdx
    add  $8, %rcx
    jmp  .Lsk
.Lsk_end:

    /* A[i*n + j] = s / d; */
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r14,%r13,8)

    add  %r9, %r14                  /* advance to row i+1 */
    dec  %r15
    jne  .Liloop

.Lnext_j:
    add  %r9, %rbp                  /* advance rowJ to j+1 */
    inc  %r13                       /* j++ */
    cmp  %r12, %r13
    jb   .Louter

    xor  %eax, %eax                 /* return 0 */
.Lret:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
