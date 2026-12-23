    .text
    .globl cholesky
    .type cholesky, @function

/*
 * long cholesky(long n, double *A)
 *
 * rdi = n
 * rsi = A
 *
 * Cholesky-Banachiewicz algorithm, reading/writing only the lower
 * triangle (row-major storage, element (i,j) at A[i*n+j]).
 *
 * for i = 0 .. n-1:
 *   for j = 0 .. i:
 *     sum = A[i][j]
 *     for k = 0 .. j-1:
 *       sum -= A[i][k] * A[j][k]
 *     if i == j:
 *       if sum <= 0: return i+1
 *       A[i][i] = sqrt(sum)
 *     else:
 *       A[i][j] = sum / A[j][j]
 * return 0
 */

cholesky:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          /* r12 = n */
    mov     %rsi, %r13          /* r13 = A */

    xor     %r14, %r14          /* r14 = i = 0 */

.i_loop:
    cmp     %r12, %r14
    jge     .done

    xor     %r15, %r15          /* r15 = j = 0 */

.j_loop:
    cmp     %r14, %r15
    jg      .i_inc              /* j > i -> move to next i */

    /* rax = address of A[i*n + j] */
    mov     %r14, %rax
    imul    %r12, %rax
    add     %r15, %rax
    lea     (%r13,%rax,8), %rax

    movsd   (%rax), %xmm0       /* sum = A[i][j] */

    xor     %rbx, %rbx          /* k = 0 */

.k_loop:
    cmp     %r15, %rbx
    jge     .k_done

    /* address of A[i*n + k] */
    mov     %r14, %rcx
    imul    %r12, %rcx
    add     %rbx, %rcx
    lea     (%r13,%rcx,8), %rcx

    /* address of A[j*n + k] */
    mov     %r15, %rdx
    imul    %r12, %rdx
    add     %rbx, %rdx
    lea     (%r13,%rdx,8), %rdx

    movsd   (%rcx), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    subsd   %xmm1, %xmm0

    inc     %rbx
    jmp     .k_loop

.k_done:
    cmp     %r14, %r15
    je      .diag

    /* off-diagonal: A[i][j] = sum / A[j][j] */
    mov     %r15, %rdx
    imul    %r12, %rdx
    add     %r15, %rdx
    lea     (%r13,%rdx,8), %rdx    /* address of A[j][j] */
    movsd   (%rdx), %xmm1
    divsd   %xmm1, %xmm0
    movsd   %xmm0, (%rax)
    jmp     .j_inc

.diag:
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jbe     .fail
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%rax)
    jmp     .j_inc

.fail:
    mov     %r14, %rax
    inc     %rax
    jmp     .epilogue

.j_inc:
    inc     %r15
    jmp     .j_loop

.i_inc:
    inc     %r14
    jmp     .i_loop

.done:
    xor     %rax, %rax

.epilogue:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size cholesky, .-cholesky
