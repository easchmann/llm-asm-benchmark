/* double nrm2(long n, const double *x)
 * Returns sqrt(sum_{i=0}^{n-1} x[i]^2).
 * SSE2 only. Four packed accumulators over 8-element blocks, then a scalar tail.
 * Leaf function: no calls, no stack use.
 */

    .text
    .globl nrm2
    .type  nrm2, @function

nrm2:
    /* if n <= 0, return 0.0 */
    test    %rdi, %rdi
    jle     .Lzero

    xorpd   %xmm0, %xmm0          /* acc0 */
    xorpd   %xmm1, %xmm1          /* acc1 */
    xorpd   %xmm2, %xmm2          /* acc2 */
    xorpd   %xmm3, %xmm3          /* acc3 */

    xor     %eax, %eax            /* i = 0 */
    mov     %rdi, %rcx
    shr     $3, %rcx              /* rcx = n / 8 full blocks */
    jz      .Ltail

.Lblock8:
    movupd    (%rsi,%rax,8), %xmm4
    movupd  16(%rsi,%rax,8), %xmm5
    movupd  32(%rsi,%rax,8), %xmm6
    movupd  48(%rsi,%rax,8), %xmm7
    mulpd   %xmm4, %xmm4
    mulpd   %xmm5, %xmm5
    mulpd   %xmm6, %xmm6
    mulpd   %xmm7, %xmm7
    addpd   %xmm4, %xmm0
    addpd   %xmm5, %xmm1
    addpd   %xmm6, %xmm2
    addpd   %xmm7, %xmm3
    add     $8, %rax
    dec     %rcx
    jnz     .Lblock8

.Ltail:
    cmp     %rdi, %rax
    jge     .Ldone
    movsd   (%rsi,%rax,8), %xmm4
    mulsd   %xmm4, %xmm4
    addsd   %xmm4, %xmm0
    inc     %rax
    jmp     .Ltail

.Ldone:
    /* reduce the four packed accumulators to one double */
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0          /* two lanes in xmm0 */
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1         /* high lane into low lane of xmm1 */
    addsd   %xmm1, %xmm0          /* total sum of squares in low lane */
    sqrtsd  %xmm0, %xmm0
    ret

.Lzero:
    xorpd   %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
