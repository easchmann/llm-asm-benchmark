/*
 * long cholesky(long n, double *A)
 *
 * Standard Cholesky-Banachiewicz algorithm, lower triangle only.
 *
 * For i = 0 to n-1:
 *   For j = 0 to i:
 *     s = A[i*n+j] - sum over k=0..j-1 of L[i*n+k]*L[j*n+k]
 *     if j < i:
 *       L[i*n+j] = s / L[j*n+j]
 *     else  (j == i):
 *       if s <= 0: return i+1
 *       L[i*n+i] = sqrt(s)
 *
 * Registers:
 *   r15 = n
 *   r14 = A
 *   r12 = i
 *   r13 = j
 *   rbx = k loop counter
 *   rbp = row_i pointer
 *   r10 = row_j pointer
 */

    .globl cholesky
    .text
    .p2align 4
cholesky:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rdi, %r15
    mov %rsi, %r14

    xor %r12, %r12

.i_loop:
    cmp %r15, %r12
    jge .done_ok

    mov %r12, %rax
    imul %r15, %rax
    lea (%r14, %rax, 8), %rbp

    xor %r13, %r13

.j_loop:
    cmp %r12, %r13
    jg .i_next

    mov %r13, %rax
    imul %r15, %rax
    lea (%r14, %rax, 8), %r10

    movsd (%rbp, %r13, 8), %xmm0

    vxorpd %xmm1, %xmm1, %xmm1
    xor %rbx, %rbx

.k_loop:
    cmp %r13, %rbx
    jge .k_done
    movsd (%rbp, %rbx, 8), %xmm2
    movsd (%r10, %rbx, 8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    inc %rbx
    jmp .k_loop

.k_done:
    subsd %xmm1, %xmm0

    cmp %r12, %r13
    jne .off_diag

    vxorpd %xmm4, %xmm4, %xmm4
    comisd %xmm4, %xmm0
    jbe .fail

    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%rbp, %r13, 8)
    jmp .j_next

.off_diag:
    movsd (%r10, %r13, 8), %xmm5
    divsd %xmm5, %xmm0
    movsd %xmm0, (%rbp, %r13, 8)

.j_next:
    inc %r13
    jmp .j_loop

.i_next:
    inc %r12
    jmp .i_loop

.done_ok:
    xor %eax, %eax
    jmp .ret

.fail:
    lea 1(%r12), %rax

.ret:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
