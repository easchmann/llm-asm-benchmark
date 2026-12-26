/* prefix_sum.S
 * void prefix_sum(long n, const long *a, long *out);
 *
 * rdi = n, rsi = a, rdx = out
 * s = 0; for i in [0, n): s += a[i]; out[i] = s;
 */

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    xorl    %ecx, %ecx          /* i = 0 (also clears upper bits of rcx) */
    xorq    %rax, %rax          /* s = 0 */
    testq   %rdi, %rdi
    jle     .Ldone              /* n <= 0: nothing to do (n >= 1 per spec) */

.Lloop:
    addq    (%rsi,%rcx,8), %rax /* s += a[i] */
    movq    %rax, (%rdx,%rcx,8) /* out[i] = s */
    incq    %rcx                /* i++ */
    cmpq    %rdi, %rcx
    jne     .Lloop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum

    /* Mark the stack as non-executable. */
    .section .note.GNU-stack,"",@progbits
