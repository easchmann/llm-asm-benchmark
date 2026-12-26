/* void prefix_sum(long n, const long *a, long *out)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = a, rdx = out
 *
 * Processes two 64-bit elements per iteration with SSE2. Each iteration
 * computes the in-register prefix sum of the pair, adds the running total
 * carried in xmm2 (broadcast to both lanes), stores the result, and updates
 * the carry. An odd final element is handled by a scalar tail.
 */

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    pxor    %xmm2, %xmm2            /* carry = {0, 0}: running sum */
    mov     %rdi, %r9
    shr     $1, %r9                 /* r9 = n / 2 full pairs */
    jz      .Ltail_check
    xor     %eax, %eax              /* i = 0 */

.Lpair_loop:
    movdqu  (%rsi,%rax,8), %xmm0    /* xmm0 = {a[i], a[i+1]} */
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1               /* xmm1 = {0, a[i]} */
    paddq   %xmm1, %xmm0            /* xmm0 = {a[i], a[i]+a[i+1]} */
    paddq   %xmm2, %xmm0            /* add running total from previous pairs */
    movdqu  %xmm0, (%rdx,%rax,8)    /* out[i], out[i+1] */
    pshufd  $0xEE, %xmm0, %xmm2     /* broadcast high lane (new running total) */
    add     $2, %rax
    dec     %r9
    jnz     .Lpair_loop

    /* here rax = 2 * (n/2); rax == n-1 when n is odd */
    test    $1, %rdi
    jz      .Ldone
    jmp     .Ltail

.Ltail_check:
    /* n == 1 (n >= 1 is guaranteed): rax = 0, running total is 0 */
    xor     %eax, %eax
    test    $1, %rdi
    jz      .Ldone

.Ltail:
    movq    %xmm2, %r10             /* running total so far */
    add     (%rsi,%rax,8), %r10     /* + a[n-1] */
    mov     %r10, (%rdx,%rax,8)     /* out[n-1] */

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
