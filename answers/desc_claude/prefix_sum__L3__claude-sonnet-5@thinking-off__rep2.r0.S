    .text
    .globl prefix_sum
    .type prefix_sum,@function

prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xorq    %rax, %rax        /* running sum */
    xorq    %rcx, %rcx        /* index */

.loop:
    cmpq    %rdi, %rcx
    jge     .done
    movq    (%rsi,%rcx,8), %r8
    addq    %r8, %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .loop

.done:
    ret

    .size prefix_sum, .-prefix_sum
