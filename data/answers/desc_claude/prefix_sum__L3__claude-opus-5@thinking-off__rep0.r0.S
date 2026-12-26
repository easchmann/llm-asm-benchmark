    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out

prefix_sum:
    xorl    %eax, %eax          # running sum = 0
    xorl    %ecx, %ecx          # index i = 0

    # Scalar loop with 4x unrolling (dependency chain is serial anyway).
    movq    %rdi, %r8
    andq    $-4, %r8            # number of elements handled by unrolled loop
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
    cmpq    %r8, %rcx
    jb      .Lloop4

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
.Lloop1:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop1

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
