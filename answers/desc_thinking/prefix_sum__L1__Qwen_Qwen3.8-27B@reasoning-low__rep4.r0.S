    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    movq    $0, %rax              # running sum s = 0
    leaq    (%rsi, %rdi, 8), %rcx # end = a + n * 8
.Lloop:
    addq    (%rsi), %rax          # s += a[i]       (3-cycle latency, critical path)
    movq    %rax, (%rdx)         # out[i] = s
    addq    $8, %rsi             # a += 8
    addq    $8, %rdx             # out += 8
    cmpq    %rsi, %rcx           # i < n?
    jne     .Lloop
    ret

    .size prefix_sum, .-prefix_sum
