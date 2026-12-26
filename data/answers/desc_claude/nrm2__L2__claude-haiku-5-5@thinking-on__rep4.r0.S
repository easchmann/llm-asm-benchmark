/* double nrm2(long n, const double *x)
 * Returns sqrt(sum_{i=0}^{n-1} x[i]^2).
 * System V AMD64: n in %rdi, x in %rsi, result in %xmm0.
 * SSE2 only. Uses 4 packed accumulators (8 doubles per iteration),
 * then a scalar tail loop. Makes no calls.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function

nrm2:
        xorpd   %xmm0, %xmm0            /* accumulators */
        xorpd   %xmm1, %xmm1
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3

        movq    %rdi, %rcx              /* rcx = n */
        xorl    %eax, %eax              /* rax = current index */

        movq    %rcx, %rdx
        shrq    $3, %rdx                /* rdx = number of 8-element blocks */
        jz      .Lcombine

        .p2align 4
.Lloop8:
        movupd  (%rsi,%rax,8), %xmm4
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
        addq    $8, %rax
        decq    %rdx
        jnz     .Lloop8

.Lcombine:
        addpd   %xmm1, %xmm0            /* merge accumulators */
        addpd   %xmm3, %xmm2
        addpd   %xmm2, %xmm0
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1           /* xmm1 low = high lane of xmm0 */
        addsd   %xmm1, %xmm0            /* xmm0 low = total sum */

        movq    %rcx, %rdx
        andq    $7, %rdx                /* remaining elements */
        jz      .Ldone

        .p2align 4
.Ltail:
        movsd   (%rsi,%rax,8), %xmm4
        mulsd   %xmm4, %xmm4
        addsd   %xmm4, %xmm0
        incq    %rax
        decq    %rdx
        jnz     .Ltail

.Ldone:
        sqrtsd  %xmm0, %xmm0
        ret

        .size   nrm2, .-nrm2

        .section .note.GNU-stack,"",@progbits
