    .text
    .globl prefix_sum
    .type prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xor     %eax, %eax          # s = 0
    xor     %ecx, %ecx          # i = 0
    test    %rdi, %rdi
    jle     .Ldone
.Lloop:
    add     (%rsi,%rcx,8), %rax # s += a[i]
    mov     %rax, (%rdx,%rcx,8) # out[i] = s
    lea     1(%rcx), %rcx
    cmp     %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
