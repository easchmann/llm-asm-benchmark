/* prefix_sum(long n, const long *a, long *out)
 *
 * out[i] = sum_{j=0..i} a[j]   for 0 <= i < n
 *
 * System V AMD64 ABI:
 *   rdi = n  (>= 1)
 *   rsi = a  (input, n qwords)
 *   rdx = out (output, n qwords, does not overlap a)
 *
 * Uses only integer scalar code (SSE2/AVX2 not required).
 */
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %ecx, %ecx              /* i = 0            */
    xorl    %eax, %eax              /* running sum = 0  */
    .p2align 4
.Lloop:
    addq    (%rsi,%rcx,8), %rax     /* sum += a[i]      */
    movq    %rax, (%rdx,%rcx,8)     /* out[i] = sum     */
    incq    %rcx                    /* ++i              */
    cmpq    %rcx, %rdi              /* i == n ?         */
    jne     .Lloop
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
