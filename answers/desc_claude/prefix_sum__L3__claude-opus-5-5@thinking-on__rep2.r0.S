    .text
    .globl prefix_sum
    .type prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax          # running sum
    xorl    %ecx, %ecx          # index i
    movq    %rdi, %r8
    subq    $4, %r8             # r8 = n - 4
    jl      .Ltail              # fewer than 4 elements total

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
    cmpq    %r8, %rcx
    jle     .Lloop4             # continue while i <= n-4

.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
.Lloop1:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop1

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
