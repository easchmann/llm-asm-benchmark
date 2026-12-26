/* void prefix_sum(long n, const long *a, long *out)
 *
 * System V calling convention:
 *   rdi = n, rsi = a, rdx = out
 *   rcx = i, rax = running sum
 */
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              /* running sum = 0 */
    xorl    %ecx, %ecx              /* i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone                  /* nothing to do if n <= 0 */
.Lloop:
    addq    (%rsi,%rcx,8), %rax     /* sum += a[i] */
    movq    %rax, (%rdx,%rcx,8)     /* out[i] = sum */
    incq    %rcx                    /* i++ */
    cmpq    %rdi, %rcx
    jb      .Lloop                  /* repeat while i < n */
.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
