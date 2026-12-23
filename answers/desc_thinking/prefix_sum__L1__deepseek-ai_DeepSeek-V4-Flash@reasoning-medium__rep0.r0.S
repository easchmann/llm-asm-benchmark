    .text
    .globl prefix_sum
    .type prefix_sum, @function
// void prefix_sum(long n, const long *a, long *out)
// rdi = n, rsi = a, rdx = out
prefix_sum:
    movq    %rdi, %rcx          # count = n
    xorl    %eax, %eax          # total = 0
.Lloop:
    testq   %rcx, %rcx
    jz      .Ldone
    movq    (%rsi), %r8         # load a[i]
    addq    %r8, %rax           # total += a[i]
    movq    %rax, (%rdx)        # out[i] = total
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jmp     .Lloop
.Ldone:
    ret
.size prefix_sum, .-prefix_sum
