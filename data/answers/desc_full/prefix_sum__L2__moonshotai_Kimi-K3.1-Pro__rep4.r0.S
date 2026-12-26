.text
.globl prefix_sum
.type prefix_sum, @function
.p2align 4
prefix_sum:
    xorl    %eax, %eax              # running sum
    xorl    %ecx, %ecx              # element index

.Lloop:
    addq    (%rsi,%rcx,8), %rax     # sum += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = sum
    incq    %rcx
    cmpq    %rcx, %rdi
    jne     .Lloop

    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
