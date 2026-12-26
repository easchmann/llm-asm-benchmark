/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computes, for i = 0..m-1 (ascending), each row of B as
 *     B[i,:] += sum_{k=i+1..m-1} A[k,i] * B[k,:]   (k ascending)
 *     B[i,:]  = alpha * B[i,:]
 *
 * Rows k > i are still unmodified when row i is processed (i ascends),
 * so the in-place update is correct. The inner loop runs over j with
 * SSE2 (2 doubles per iteration) plus a scalar tail. Products and sums
 * are kept separate (no FMA), and the summation order over k matches
 * the reference loop.
 *
 * Arguments (System V AMD64):
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */

    .text
    .globl trmm
    .type  trmm, @function

trmm:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12              # r12 = m
    mov  %rsi, %r13              # r13 = n
    mov  %rdx, %r14              # r14 = A
    mov  %rcx, %r15              # r15 = B
    unpcklpd %xmm0, %xmm0        # xmm0 = {alpha, alpha}

    xor  %rbx, %rbx              # i = 0
.Li_loop:
    cmp  %r12, %rbx
    jge  .Ldone

    # r9 = &B[i*n]
    mov  %rbx, %rax
    imul %r13, %rax
    lea  (%r15,%rax,8), %r9

    lea  1(%rbx), %rbp           # k = i + 1
.Lk_loop:
    cmp  %r12, %rbp
    jge  .Lk_done

    # xmm1 = {a, a} with a = A[k*m + i]
    mov  %rbp, %rax
    imul %r12, %rax
    add  %rbx, %rax
    movsd (%r14,%rax,8), %xmm1
    unpcklpd %xmm1, %xmm1

    # r10 = &B[k*n]
    mov  %rbp, %rax
    imul %r13, %rax
    lea  (%r15,%rax,8), %r10

    # B[i,j] += a * B[k,j], vectorized by 2 over j
    xor  %r8, %r8               # j = 0
.Lj2:
    lea  2(%r8), %rax
    cmp  %r13, %rax
    jg   .Lj_tail
    movupd (%r10,%r8,8), %xmm2
    mulpd  %xmm1, %xmm2
    movupd (%r9,%r8,8), %xmm3
    addpd  %xmm2, %xmm3
    movupd %xmm3, (%r9,%r8,8)
    add  $2, %r8
    jmp  .Lj2

.Lj_tail:
    cmp  %r13, %r8
    jge  .Lk_next
    movsd (%r10,%r8,8), %xmm2
    mulsd  %xmm1, %xmm2
    movsd (%r9,%r8,8), %xmm3
    addsd  %xmm2, %xmm3
    movsd %xmm3, (%r9,%r8,8)
    inc  %r8
    jmp  .Lj_tail

.Lk_next:
    inc  %rbp
    jmp  .Lk_loop

.Lk_done:
    # B[i,:] *= alpha
    xor  %r8, %r8
.Lsc2:
    lea  2(%r8), %rax
    cmp  %r13, %rax
    jg   .Lsc_tail
    movupd (%r9,%r8,8), %xmm2
    mulpd  %xmm0, %xmm2
    movupd %xmm2, (%r9,%r8,8)
    add  $2, %r8
    jmp  .Lsc2

.Lsc_tail:
    cmp  %r13, %r8
    jge  .Li_next
    movsd (%r9,%r8,8), %xmm2
    mulsd  %xmm0, %xmm2
    movsd %xmm2, (%r9,%r8,8)
    inc  %r8
    jmp  .Lsc_tail

.Li_next:
    inc  %rbx
    jmp  .Li_loop

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
