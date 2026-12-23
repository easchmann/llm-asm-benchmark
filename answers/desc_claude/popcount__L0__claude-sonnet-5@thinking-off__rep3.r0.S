    .globl popcount
    .text
popcount:
    # rdi = n, rsi = a, rdx = counts
    xor     %rcx, %rcx          # i = 0
.loop:
    cmp     %rdi, %rcx
    jge     .done
    movq    (%rsi,%rcx,8), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx,%rcx,8)
    inc     %rcx
    jmp     .loop
.done:
    ret
