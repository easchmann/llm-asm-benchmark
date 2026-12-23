    .text
    .globl prefix_sum
    .type prefix_sum, @function
# void prefix_sum(long n /* rdi */, const long *a /* rsi */, long *out /* rdx */)
prefix_sum:
    xorl    %eax, %eax              # rax = running sum = 0
    xorl    %ecx, %ecx              # rcx = i = 0
.Lloop:
    addq    (%rsi,%rcx,8), %rax     # rax += a[i]  (64-bit wraparound add)
    movq    %rax, (%rdx,%rcx,8)     # out[i] = rax
    incq    %rcx                    # i++
    cmpq    %rdi, %rcx              # i < n ?
    jb      .Lloop
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
