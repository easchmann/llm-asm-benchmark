/* prefix_sum: out[i] = a[0] + a[1] + ... + a[i]
 *
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *
 * System V AMD64 ABI, GNU as, AT&T syntax.
 * Uses only base x86-64 integer instructions. No calls are made.
 */

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    testq   %rdi, %rdi          /* if n <= 0, nothing to do */
    jle     .Ldone

    xorl    %eax, %eax          /* running sum = 0 */
    xorl    %ecx, %ecx          /* i = 0 */

.Lloop:
    addq    (%rsi,%rcx,8), %rax /* sum += a[i]        (wraps as two's complement) */
    movq    %rax, (%rdx,%rcx,8) /* out[i] = sum */
    incq    %rcx                /* i++ */
    cmpq    %rdi, %rcx
    jl      .Lloop              /* while i < n */

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
