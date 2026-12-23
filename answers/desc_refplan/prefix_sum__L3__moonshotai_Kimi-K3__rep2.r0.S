/* void prefix_sum(long n, const long *a, long *out)
 *
 * rdi = n (>= 1), rsi = a, rdx = out
 * rcx = i, rax = running sum
 * Only caller-saved registers are used.
 */
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              /* running sum = 0 */
    xorl    %ecx, %ecx              /* i = 0 */
.Lloop:
    addq    (%rsi,%rcx,8), %rax     /* sum += a[i] */
    movq    %rax, (%rdx,%rcx,8)     /* out[i] = sum (inclusive) */
    incq    %rcx                    /* ++i */
    cmpq    %rdi, %rcx              /* i < n ? */
    jb      .Lloop
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
