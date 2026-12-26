    .text
    .globl  prefix_sum
    .type   prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
#   rax = running sum, rcx = index i
prefix_sum:
    xorl    %eax, %eax          # running sum = 0
    xorl    %ecx, %ecx          # i = 0
.Lloop:
    cmpq    %rdi, %rcx          # while (i < n)
    jge     .Ldone
    addq    (%rsi,%rcx,8), %rax # sum += a[i]
    movq    %rax, (%rdx,%rcx,8) # out[i] = sum
    incq    %rcx                # ++i
    jmp     .Lloop
.Ldone:
    ret
    .size   prefix_sum, .-prefix_sum
