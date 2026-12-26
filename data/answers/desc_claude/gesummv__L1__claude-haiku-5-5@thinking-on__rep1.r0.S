/* gesummv: y = alpha * A*x + beta * B*x, with tmp[i] = (A*x)[i]
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y)
 *
 * Register mapping on entry (System V AMD64):
 *   rdi = n, xmm0 = alpha, xmm1 = beta,
 *   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
 *
 * Uses SSE2 only. Two dot products (A row and B row) are computed per
 * row with 2-wide packed accumulators, with a scalar tail for odd n.
 */

    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    test    %rdi, %rdi
    jle     .Lret                 /* n <= 0: nothing to do */

    push    %rbx
    push    %r12
    push    %r13

    mov     %rdi, %rbx
    shl     $3, %rbx              /* rbx = row stride in bytes = n*8 */
    mov     %rdi, %r13
    and     $-2, %r13             /* r13 = n rounded down to even */

    xor     %eax, %eax            /* i = 0 */
    mov     %rsi, %r10            /* r10 = pointer to row i of A */
    mov     %rdx, %r11            /* r11 = pointer to row i of B */

.Lrow:
    cmp     %rdi, %rax
    jge     .Ldone

    xorpd   %xmm2, %xmm2          /* packed accumulator for A*x */
    xorpd   %xmm3, %xmm3          /* packed accumulator for B*x */
    xor     %r12d, %r12d          /* j = 0 */

    cmp     %r13, %r12
    jge     .Ltail

.Lvec:
    movupd  (%r8,%r12,8), %xmm5   /* x[j], x[j+1] */
    movupd  (%r10,%r12,8), %xmm4  /* A[i][j], A[i][j+1] */
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm2
    movupd  (%r11,%r12,8), %xmm6  /* B[i][j], B[i][j+1] */
    mulpd   %xmm5, %xmm6
    addpd   %xmm6, %xmm3
    add     $2, %r12
    cmp     %r13, %r12
    jl      .Lvec

.Ltail:
    cmp     %rdi, %r12
    jge     .Lreduce
    movsd   (%r8,%r12,8), %xmm5
    movsd   (%r10,%r12,8), %xmm4
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2
    movsd   (%r11,%r12,8), %xmm6
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3

.Lreduce:
    /* horizontal add of the two lanes of xmm2 and xmm3 into lane 0 */
    movapd  %xmm2, %xmm4
    unpckhpd %xmm4, %xmm4
    addsd   %xmm4, %xmm2          /* xmm2[0] = sum of A[i][:] * x[:] */
    movapd  %xmm3, %xmm6
    unpckhpd %xmm6, %xmm6
    addsd   %xmm6, %xmm3          /* xmm3[0] = sum of B[i][:] * x[:] */

    movsd   %xmm2, (%rcx,%rax,8)  /* tmp[i] = (A*x)[i] */

    mulsd   %xmm0, %xmm2          /* alpha * tmp[i] */
    mulsd   %xmm1, %xmm3          /* beta * y[i] (partial) */
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r9,%rax,8)   /* y[i] = alpha*tmp[i] + beta*(B*x)[i] */

    add     %rbx, %r10
    add     %rbx, %r11
    inc     %rax
    jmp     .Lrow

.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbx
.Lret:
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
