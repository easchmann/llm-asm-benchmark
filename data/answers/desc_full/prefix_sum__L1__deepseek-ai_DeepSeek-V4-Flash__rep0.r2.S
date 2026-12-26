    .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor    %eax, %eax          # running sum = 0
    xor    %ecx, %ecx          # index i = 0

.Lloop:
    mov    (%rsi, %rcx, 8), %r8   # load a[i]
    add    %r8, %rax              # s += a[i]
    mov    %rax, (%rdx, %rcx, 8)  # out[i] = s
    inc    %rcx
    cmp    %rcx, %rdi
    jg     .Lloop

    ret
    .size prefix_sum, .-prefix_sum
