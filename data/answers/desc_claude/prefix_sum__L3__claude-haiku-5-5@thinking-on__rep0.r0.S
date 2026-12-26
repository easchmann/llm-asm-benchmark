/* prefix_sum.S
 * void prefix_sum(long n, const long *a, long *out);
 *   out[i] = a[0] + a[1] + ... + a[i]   for 0 <= i < n
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = a, rdx = out
 * Clobbers only caller-saved registers (rax, rcx).
 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    xorq    %rax, %rax              /* running sum = 0          */
    xorq    %rcx, %rcx              /* i = 0                    */
    cmpq    %rdi, %rcx              /* if n <= 0, nothing to do */
    jge     .Ldone

.Lloop:
    addq    (%rsi,%rcx,8), %rax     /* sum += a[i]              */
    movq    %rax, (%rdx,%rcx,8)     /* out[i] = sum             */
    incq    %rcx                    /* i++                      */
    cmpq    %rdi, %rcx
    jl      .Lloop                  /* while i < n              */

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
