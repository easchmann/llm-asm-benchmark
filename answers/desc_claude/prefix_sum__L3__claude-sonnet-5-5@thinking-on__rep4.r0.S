    .text
    .globl prefix_sum
    .type prefix_sum, @function
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax          # running sum
    movq    %rdi, %rcx
    shrq    $1, %rcx            # number of pairs
    jz      .Ltail
.Lloop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    8(%rsi), %rax
    movq    %rax, 8(%rdx)
    addq    $16, %rsi
    addq    $16, %rdx
    decq    %rcx
    jnz     .Lloop
.Ltail:
    testq   $1, %rdi
    jz      .Ldone
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
