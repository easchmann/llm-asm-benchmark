/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * Row-major: A is ni x nk, B is nk x nj, C is ni x nj.
 * For each row i: C[i][:] *= beta; then for each k and j:
 *     C[i][j] += (alpha * A[i][k]) * B[k][j]
 * Uses SSE2 packed doubles with a scalar tail for odd nj.
 *
 * Arguments (System V):
 *   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
 *   rcx = C, r8 = A, r9 = B
 */

    .text
    .globl gemm
    .type  gemm, @function

gemm:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    /* Working copies of arguments */
    mov    %rsi, %r15          /* r15 = nj                     */
    mov    %rdx, %rbp          /* rbp = nk                     */
    mov    %r9,  %r14          /* r14 = B base                 */
    mov    %rcx, %r12          /* r12 = C row pointer          */
    mov    %r8,  %r13          /* r13 = A row pointer          */
    /* rdi = ni (row counter) */

    /* Broadcast alpha and beta into both lanes */
    unpcklpd %xmm0, %xmm0      /* xmm0 = {alpha, alpha}        */
    unpcklpd %xmm1, %xmm1      /* xmm1 = {beta,  beta}         */

.Lrow:
    test   %rdi, %rdi
    jz     .Ldone

    /* ---- C[i][j] *= beta ---- */
    xor    %ebx, %ebx          /* rbx = j                      */
    mov    %r15, %rax
    and    $-2, %rax           /* rax = even bound for packed  */
.Lscale_pk:
    cmp    %rax, %rbx
    jge    .Lscale_tail
    movupd (%r12,%rbx,8), %xmm2
    mulpd  %xmm1, %xmm2
    movupd %xmm2, (%r12,%rbx,8)
    add    $2, %rbx
    jmp    .Lscale_pk
.Lscale_tail:
    cmp    %r15, %rbx
    jge    .Lscale_done
    movsd  (%r12,%rbx,8), %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, (%r12,%rbx,8)
.Lscale_done:

    /* ---- for k: C[i][:] += (alpha*A[i][k]) * B[k][:] ---- */
    xor    %r11d, %r11d        /* r11 = k                      */
.Lk:
    cmp    %rbp, %r11
    jge    .Lk_done

    /* xmm2 = {t, t} with t = alpha * A[i][k] */
    movsd  (%r13,%r11,8), %xmm2
    mulsd  %xmm0, %xmm2
    unpcklpd %xmm2, %xmm2

    /* r8 = &B[k][0] = r14 + k*nj*8 */
    mov    %r11, %r8
    imul   %r15, %r8
    lea    (%r14,%r8,8), %r8

    xor    %ebx, %ebx          /* rbx = j                      */
    mov    %r15, %rax
    and    $-2, %rax
.Lk_pk:
    cmp    %rax, %rbx
    jge    .Lk_tail
    movupd (%r8,%rbx,8), %xmm3     /* B[k][j..j+1]             */
    mulpd  %xmm2, %xmm3            /* t * B                    */
    movupd (%r12,%rbx,8), %xmm4    /* C[i][j..j+1]             */
    addpd  %xmm3, %xmm4
    movupd %xmm4, (%r12,%rbx,8)
    add    $2, %rbx
    jmp    .Lk_pk
.Lk_tail:
    cmp    %r15, %rbx
    jge    .Lk_next
    movsd  (%r8,%rbx,8), %xmm3
    mulsd  %xmm2, %xmm3
    movsd  (%r12,%rbx,8), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%r12,%rbx,8)
.Lk_next:
    inc    %r11
    jmp    .Lk
.Lk_done:

    /* Advance to next row: C += nj, A += nk (in doubles) */
    lea    (%r12,%r15,8), %r12
    lea    (%r13,%rbp,8), %r13
    dec    %rdi
    jmp    .Lrow

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .size  gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
