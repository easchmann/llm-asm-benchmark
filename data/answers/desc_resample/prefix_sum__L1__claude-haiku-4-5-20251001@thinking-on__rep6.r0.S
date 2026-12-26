.globl prefix_sum
prefix_sum:
    xorq %rax, %rax         # s = 0 (accumulator)
    xorq %rcx, %rcx         # i = 0 (loop counter)
    
.loop:
    cmpq %rdi, %rcx         # compare i with n
    jge .done                # if i >= n, exit loop
    
    addq (%rsi,%rcx,8), %rax    # s += a[i]
    movq %rax, (%rdx,%rcx,8)    # out[i] = s
    
    incq %rcx                # i++
    jmp .loop
    
.done:
    ret
