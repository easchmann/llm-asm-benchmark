    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

/* void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 *   rax = running sum, rcx = index i
 */
prefix_sum:
    xorl    %eax, %eax          /* s = 0 */
    xorl    %ecx, %ecx          /* i = 0 */
.Lloop:                         /* n >= 1, so enter loop directly */
    addq    (%rsi,%rcx,8), %rax /* s += a[i] */
    movq    %rax, (%rdx,%rcx,8) /* out[i] = s */
    incq    %rcx                /* i++ */
    cmpq    %rdi, %rcx          /* i < n ? */
    jb      .Lloop
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
