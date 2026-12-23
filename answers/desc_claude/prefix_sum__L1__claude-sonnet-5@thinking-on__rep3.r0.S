    .text
    .globl prefix_sum
    .type prefix_sum,@function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xorq    %rax, %rax        /* running sum s = 0 */
    xorq    %rcx, %rcx        /* index i = 0 */

.Lloop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    movq    (%rsi,%rcx,8), %r8
    addq    %r8, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
