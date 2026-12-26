    .text
    .globl prefix_sum

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor %ecx, %ecx          # i = 0
    xor %eax, %eax          # running sum = 0
.Lloop:
    mov (%rsi,%rcx,8), %r11
    add %r11, %rax
    mov %rax, (%rdx,%rcx,8)
    inc %rcx
    cmp %rdi, %rcx
    jl .Lloop
    ret
