.globl prefix_sum
.text
prefix_sum:
    /* rdi = n, rsi = a, rdx = out */
    xorq    %rax, %rax        /* running sum */
    xorq    %rcx, %rcx        /* index */
.loop:
    cmpq    %rdi, %rcx
    jge     .done
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .loop
.done:
    ret
