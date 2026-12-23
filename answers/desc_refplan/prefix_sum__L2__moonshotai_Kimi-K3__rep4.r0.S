/* prefix_sum: void prefix_sum(long n, const long *a, long *out)
 *
 * System V calling convention:
 *   rdi = n, rsi = a, rdx = out
 *
 * Computes out[i] = sum of a[0..i] (inclusive prefix sum).
 * Scalar loop: each output depends on the previous running sum.
 * Only caller-saved registers are used; no spills, no calls.
 */
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              /* rax = running sum = 0 */
    xorl    %ecx, %ecx              /* rcx = i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone                  /* if n <= 0, nothing to do */
.Lloop:
    addq    (%rsi,%rcx,8), %rax     /* sum += a[i] (wraps on overflow) */
    movq    %rax, (%rdx,%rcx,8)     /* out[i] = sum */
    incq    %rcx                    /* i++ */
    cmpq    %rdi, %rcx
    jb      .Lloop                  /* loop while i < n */
.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
