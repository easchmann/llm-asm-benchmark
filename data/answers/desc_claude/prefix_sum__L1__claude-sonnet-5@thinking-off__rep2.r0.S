        .globl prefix_sum
        .text
prefix_sum:
        /* rdi = n, rsi = a, rdx = out */
        xorq    %rax, %rax        /* running sum s = 0 */
        xorq    %rcx, %rcx        /* index i = 0 */

.Lloop:
        cmpq    %rdi, %rcx
        jge     .Ldone
        addq    (%rsi,%rcx,8), %rax
        movq    %rax, (%rdx,%rcx,8)
        incq    %rcx
        jmp     .Lloop

.Ldone:
        ret
