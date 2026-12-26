/*
 * void prefix_sum(long n, const long *a, long *out)
 *
 * out[i] = a[0] + ... + a[i], computed with 64-bit wrapping addition.
 *
 * System V AMD64 arguments:
 *   %rdi = n, %rsi = a, %rdx = out
 */

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    xorl    %eax, %eax              /* s = 0 */
    xorl    %ecx, %ecx              /* i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0: nothing to do */

.Lloop:
    addq    (%rsi,%rcx,8), %rax     /* s += a[i] */
    movq    %rax, (%rdx,%rcx,8)     /* out[i] = s */
    incq    %rcx                    /* i++ */
    cmpq    %rdi, %rcx
    jl      .Lloop                  /* while i < n */

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
