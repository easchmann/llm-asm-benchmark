/* prefix_sum: void prefix_sum(long n, const long *a, long *out)
 *
 * System V calling convention:
 *   rdi = n   (number of elements, n >= 1)
 *   rsi = a   (input array of n 64-bit longs)
 *   rdx = out (output array of n 64-bit longs)
 *
 * Computes: out[i] = a[0] + a[1] + ... + a[i]
 *
 * The prefix sum is an inherently serial recurrence, so a scalar
 * accumulation loop sustains 1 element/cycle (limited only by the
 * 1-cycle latency of the integer add chain); vector instructions
 * cannot beat that dependency chain here.
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    testq   %rdi, %rdi
    je      .Ldone                  /* guard (n >= 1 per contract) */
    xorl    %eax, %eax              /* rax = running total = 0      */
    xorl    %ecx, %ecx              /* rcx = index i = 0            */
.Lloop:
    addq    (%rsi,%rcx,8), %rax     /* total += a[i]                */
    movq    %rax, (%rdx,%rcx,8)     /* out[i] = total               */
    incq    %rcx                    /* ++i                          */
    cmpq    %rcx, %rdi
    jne     .Lloop                  /* repeat until i == n          */
.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
