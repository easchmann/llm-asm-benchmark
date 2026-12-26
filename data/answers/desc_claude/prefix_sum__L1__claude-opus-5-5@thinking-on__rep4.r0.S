# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xorl    %eax, %eax              # s = 0
        cmpq    $4, %rdi
        jl      .Ltail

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
        subq    $4, %rdi
        cmpq    $4, %rdi
        jge     .Lloop4

.Ltail:
        testq   %rdi, %rdi
        jle     .Ldone
.Lloop1:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lloop1

.Ldone:
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
