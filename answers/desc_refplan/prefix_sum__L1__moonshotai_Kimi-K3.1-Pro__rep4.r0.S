.text
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    xorl    %eax, %eax              # running sum s = 0
    xorl    %ecx, %ecx              # element index i = 0

.Lprefix_sum_loop:
    movq    (%rsi,%rcx,8), %r8       # load a[i]
    addq    %r8, %rax               # s += a[i] (64-bit wraparound)
    movq    %rax, (%rdx,%rcx,8)      # out[i] = s
    incq    %rcx                    # ++i
    cmpq    %rdi, %rcx
    jl      .Lprefix_sum_loop        # continue while i < n

    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
