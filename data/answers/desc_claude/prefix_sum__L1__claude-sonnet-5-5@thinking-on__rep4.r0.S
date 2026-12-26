    .text
    .globl prefix_sum
    .type prefix_sum, @function
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax          # s = 0
    movq    %rdi, %rcx
    shrq    $2, %rcx            # rcx = n / 4
    jz      .Ltail_check
.Lloop4:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    8(%rsi), %rax
    movq    %rax, 8(%rdx)
    addq    16(%rsi), %rax
    movq    %rax, 16(%rdx)
    addq    24(%rsi), %rax
    movq    %rax, 24(%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lloop4
.Ltail_check:
    andq    $3, %rdi            # remaining elements
    jz      .Ldone
.Ltail:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail
.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
