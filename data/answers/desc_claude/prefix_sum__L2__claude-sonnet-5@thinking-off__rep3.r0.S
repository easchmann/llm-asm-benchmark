    .text
    .globl prefix_sum
    .type prefix_sum,@function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xor     %rax, %rax        /* running sum = 0 */
    xor     %rcx, %rcx        /* index i = 0 */

.Lloop:
    cmp     %rdi, %rcx
    jge     .Ldone
    movq    (%rsi,%rcx,8), %r8
    addq    %r8, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lloop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
