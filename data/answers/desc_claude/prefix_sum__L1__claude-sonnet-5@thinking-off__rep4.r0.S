    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xor     %rax, %rax        /* running sum s = 0 */
    xor     %rcx, %rcx        /* index i = 0 */

    test    %rdi, %rdi
    jle     .Ldone

.Lloop:
    movq    (%rsi,%rcx,8), %r8
    addq    %r8, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
