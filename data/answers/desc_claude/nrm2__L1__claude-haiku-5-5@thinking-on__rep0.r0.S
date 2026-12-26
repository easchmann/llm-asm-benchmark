/* nrm2: Euclidean norm of a double vector.
 * double nrm2(long n, const double *x)
 * Computes sqrt(sum_{i=0}^{n-1} x[i]*x[i]) using SSE2 scalar ops.
 * Four independent accumulators are used to hide addsd latency.
 * Arguments: %rdi = n, %rsi = x. Result returned in %xmm0.
 */

    .text
    .globl nrm2
    .type  nrm2, @function

nrm2:
    test    %rdi, %rdi              /* n <= 0: return 0.0 (defensive) */
    jle     .Lzero

    xorpd   %xmm0, %xmm0            /* s0 */
    xorpd   %xmm1, %xmm1            /* s1 */
    xorpd   %xmm2, %xmm2            /* s2 */
    xorpd   %xmm3, %xmm3            /* s3 */
    xor     %eax, %eax              /* i = 0 */

    mov     %rdi, %rcx
    shr     $2, %rcx                /* rcx = n / 4 (blocks of 4) */
    jz      .Ltail

.Lloop4:
    movsd   (%rsi,%rax,8), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0

    movsd   8(%rsi,%rax,8), %xmm5
    mulsd   %xmm5, %xmm5
    addsd   %xmm5, %xmm1

    movsd   16(%rsi,%rax,8), %xmm6
    mulsd   %xmm6, %xmm6
    addsd   %xmm6, %xmm2

    movsd   24(%rsi,%rax,8), %xmm7
    mulsd   %xmm7, %xmm7
    addsd   %xmm7, %xmm3

    add     $4, %rax
    dec     %rcx
    jnz     .Lloop4

    /* combine the four partial sums */
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

.Ltail:
    mov     %rdi, %rcx
    and     $3, %rcx                /* rcx = n % 4 remaining elements */
    jz      .Ldone

.Lloop1:
    movsd   (%rsi,%rax,8), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    inc     %rax
    dec     %rcx
    jnz     .Lloop1

.Ldone:
    sqrtsd  %xmm0, %xmm0
    ret

.Lzero:
    xorpd   %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
