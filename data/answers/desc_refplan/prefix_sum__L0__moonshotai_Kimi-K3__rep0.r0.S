/* void prefix_sum(long n, const long *a, long *out)
 *
 * Inclusive prefix sum:
 *     long s = 0;
 *     for (long i = 0; i < n; i++) { s += a[i]; out[i] = s; }
 *
 * System V AMD64 calling convention:
 *     rdi = n, rsi = a, rdx = out
 *     rax = running sum s, rcx = index i (both caller-saved, nothing saved)
 *
 * n >= 1 is guaranteed, so no entry test is needed; the index i counts
 * upward by 1 from 0 and reaches n exactly, so "i != n" is a valid
 * loop-continuation test.  64-bit adds wrap on overflow (two's complement),
 * matching C signed-overflow-idiom expectations for this loop form.
 */
    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              /* s = 0 */
    xorl    %ecx, %ecx              /* i = 0 */
.Lloop:
    addq    (%rsi,%rcx,8), %rax     /* s += a[i]  */
    movq    %rax, (%rdx,%rcx,8)     /* out[i] = s */
    incq    %rcx                    /* i++        */
    cmpq    %rcx, %rdi
    jne     .Lloop                  /* while (i != n) */
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
