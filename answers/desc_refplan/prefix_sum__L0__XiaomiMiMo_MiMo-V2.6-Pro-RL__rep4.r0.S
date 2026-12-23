/* prefix_sum(long n, const long *a, long *out)
 *
 * out[i] = a[0] + a[1] + ... + a[i]   for i = 0 .. n-1
 *
 * System V AMD64:  n in %rdi,  a in %rsi,  out in %rdx
 * All registers used are caller-saved; no stack frame, no calls.
 */

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xorl    %eax, %eax              /* s = 0                              */
        xorl    %ecx, %ecx              /* i = 0                              */

.Lloop:
        cmpq    %rdi, %rcx              /* i < n ?  (also handles n == 0)     */
        jge     .Ldone

        addq    (%rsi,%rcx,8), %rax     /* s += a[i]                          */
        movq    %rax, (%rdx,%rcx,8)     /* out[i] = s                         */
        incq    %rcx                    /* ++i                                */
        jmp     .Lloop

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
