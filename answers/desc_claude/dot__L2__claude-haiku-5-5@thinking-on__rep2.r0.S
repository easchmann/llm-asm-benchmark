/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:
 *   n -> %rdi, x -> %rsi, y -> %rdx, return value in %xmm0.
 *
 * Uses SSE2 only. Main loop processes 8 doubles per iteration using
 * four independent 2-lane accumulators to hide addpd latency.
 * Leftover elements (n mod 8) are handled by a scalar loop.
 * Unaligned loads (movupd) are used, so no alignment is required.
 * Makes no calls and touches no stack memory.
 */

    .text
    .globl  dot
    .type   dot, @function
    .p2align 4

dot:
    xorpd   %xmm0, %xmm0            /* acc0 = {0, 0} */
    xorpd   %xmm1, %xmm1            /* acc1 */
    xorpd   %xmm2, %xmm2            /* acc2 */
    xorpd   %xmm3, %xmm3            /* acc3 */

    movq    %rdi, %r9
    andq    $-8, %r9                /* r9 = n rounded down to multiple of 8 */
    xorl    %eax, %eax              /* i = 0 */

    cmpq    %r9, %rax
    jae     .Lvec_done

    .p2align 4
.Lvec_loop:
    movupd  (%rsi,%rax,8), %xmm4
    movupd  (%rdx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm0

    movupd  16(%rsi,%rax,8), %xmm4
    movupd  16(%rdx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm1

    movupd  32(%rsi,%rax,8), %xmm4
    movupd  32(%rdx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm2

    movupd  48(%rsi,%rax,8), %xmm4
    movupd  48(%rdx,%rax,8), %xmm5
    mulpd   %xmm5, %xmm4
    addpd   %xmm4, %xmm3

    addq    $8, %rax
    cmpq    %r9, %rax
    jb      .Lvec_loop

.Lvec_done:
    /* Combine the four accumulators into xmm0. */
    addpd   %xmm1, %xmm0
    addpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0

    /* Horizontal add: low lane += high lane. */
    movapd  %xmm0, %xmm1
    unpckhpd %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    /* Scalar tail for remaining n mod 8 elements. */
    cmpq    %rdi, %rax
    jae     .Ldone

    .p2align 4
.Ltail_loop:
    movsd   (%rsi,%rax,8), %xmm4
    mulsd   (%rdx,%rax,8), %xmm4
    addsd   %xmm4, %xmm0
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Ltail_loop

.Ldone:
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
