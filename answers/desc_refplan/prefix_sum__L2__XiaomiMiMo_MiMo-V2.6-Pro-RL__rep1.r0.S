/* prefix_sum: out[i] = sum_{j=0..i} a[j], 0 <= i < n
 *
 * void prefix_sum(long n, const long *a, long *out);
 *   rdi = n, rsi = a, rdx = out  (System V AMD64 ABI)
 *
 * Simple scalar loop: each output element depends on the previous
 * running sum, so the accumulation is inherently serial.
 * Uses only caller-saved registers; nothing is pushed.
 */

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xorl    %eax, %eax          /* rax = running sum = 0  (whole rax zeroed) */
        xorl    %ecx, %ecx          /* rcx = i = 0 */

        .p2align 4,,15
.Lloop:
        cmpq    %rdi, %rcx          /* i >= n ?                */
        jge     .Ldone
        addq    (%rsi,%rcx,8), %rax /* sum += a[i]             */
        movq    %rax, (%rdx,%rcx,8) /* out[i] = sum            */
        incq    %rcx                /* i++                     */
        jmp     .Lloop

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
