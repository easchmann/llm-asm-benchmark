.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum = 0
    xorl    %ecx, %ecx              # i = 0

.Lprefix_sum_loop:
    movq    (%rsi,%rcx,8), %r8      # load a[i]
    addq    %r8, %rax               # running sum += a[i]
    movq    %rax, (%rdx,%rcx,8)     # out[i] = running sum
    incq    %rcx                    # ++i
    cmpq    %rdi, %rcx
    jl      .Lprefix_sum_loop

    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
