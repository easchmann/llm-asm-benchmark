.globl prefix_sum
.text
prefix_sum:
    xorq    %rax, %rax          # running sum s = 0
    xorq    %rcx, %rcx          # index i = 0

.loop:
    cmpq    %rdi, %rcx
    jge     .done
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .loop

.done:
    ret
