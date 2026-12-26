/* prefix_sum: out[i] = a[0] + ... + a[i]  (64-bit signed, wraparound on overflow)
 *
 * void prefix_sum(long n, const long *a, long *out)
 *   rdi = n, rsi = a, rdx = out
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    xorl    %eax, %eax              /* i = 0            */
    xorl    %ecx, %ecx              /* s = 0            */
    testq   %rdi, %rdi              /* if n <= 0, done  */
    jle     .Ldone

.Lloop:
    addq    (%rsi,%rax,8), %rcx     /* s += a[i]        */
    movq    %rcx, (%rdx,%rax,8)     /* out[i] = s       */
    incq    %rax                    /* i++              */
    cmpq    %rdi, %rax
    jl      .Lloop                  /* while i < n      */

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
