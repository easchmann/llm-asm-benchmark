/* void prefix_sum(long n, const long *a, long *out)
 *
 * rdi = n, rsi = a, rdx = out
 * out[i] = a[0] + ... + a[i]
 *
 * Signed overflow wraps (two's complement), matching the
 * behavior of the addq instruction.
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    testq   %rdi, %rdi            /* if n <= 0, nothing to do */
    jle     .Ldone

    xorl    %ecx, %ecx            /* i = 0 */
    xorq    %rax, %rax            /* running sum = 0 */

.Lloop:
    addq    (%rsi,%rcx,8), %rax   /* sum += a[i] */
    movq    %rax, (%rdx,%rcx,8)   /* out[i] = sum */
    incq    %rcx                  /* i++ */
    cmpq    %rdi, %rcx
    jl      .Lloop                /* while i < n */

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
