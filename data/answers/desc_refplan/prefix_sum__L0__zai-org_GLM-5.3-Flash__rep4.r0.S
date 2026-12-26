# void prefix_sum(long n, const long *a, long *out)
# out[i] = sum of a[0..i]
# Uses scalar loop since each element depends on the previous sum.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax          # s = 0
    xorl    %ecx, %ecx          # i = 0
.Lloop:
    addq    (%rsi,%rcx,8), %rax # s += a[i]
    movq    %rax, (%rdx,%rcx,8) # out[i] = s
    incq    %rcx
    cmpq    %rcx, %rdi
    jne     .Lloop              # loop while i != n
    retq
    .size  prefix_sum, .-prefix_sum
