.globl popcount
popcount:
    xor %rcx, %rcx
.loop:
    cmp %rcx, %rdi
    jge .done
    popcntq (%rsi, %rcx, 8), %rax
    movq %rax, (%rdx, %rcx, 8)
    inc %rcx
    jmp .loop
.done:
    ret
