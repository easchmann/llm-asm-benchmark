    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax              # s = 0
    xorl    %ecx, %ecx              # i = 0

    movq    %rdi, %r11
    andq    $-4, %r11               # r11 = n & ~3  (count of full 4-blocks)
    testq   %r11, %r11
    jle     .Ltail

.Lloop4:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    addq    8(%rsi,%rcx,8), %rax
    movq    %rax, 8(%rdx,%rcx,8)
    addq    16(%rsi,%rcx,8), %rax
    movq    %rax, 16(%rdx,%rcx,8)
    addq    24(%rsi,%rcx,8), %rax
    movq    %rax, 24(%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jb      .Lloop4

.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
.Lloop1:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop1

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
