    .text
    .globl prefix_sum
    .type prefix_sum,@function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor     %rax, %rax        # s = 0
    xor     %rcx, %rcx        # i = 0

.Lloop:
    cmp     %rdi, %rcx
    jge     .Ldone

    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)

    inc     %rcx
    jmp     .Lloop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
