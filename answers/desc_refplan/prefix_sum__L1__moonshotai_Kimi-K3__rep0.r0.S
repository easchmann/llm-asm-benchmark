/* void prefix_sum(long n, const long *a, long *out)
 *
 *   rdi = n, rsi = a, rdx = out
 *   rax = running sum s, rcx = index i
 *
 * Each out[i] depends on the previous sum, so a scalar loop is used.
 * n >= 1, so a do-while loop is correct without a pre-check.
 */
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              /* s = 0 */
    xorl    %ecx, %ecx              /* i = 0 */
.Lloop:
    add     (%rsi,%rcx,8), %rax     /* s += a[i] */
    mov     %rax, (%rdx,%rcx,8)     /* out[i] = s */
    inc     %rcx                    /* i++ */
    cmp     %rcx, %rdi              /* i == n ? */
    jne     .Lloop
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
