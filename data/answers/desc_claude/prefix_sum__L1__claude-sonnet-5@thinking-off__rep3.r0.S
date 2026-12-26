    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xorq    %rax, %rax        /* running sum s = 0 */
    xorq    %rcx, %rcx        /* index i = 0 */

    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
