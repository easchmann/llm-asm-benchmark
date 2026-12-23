.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    xorq %rax, %rax         # accumulator s = 0
    xorq %rcx, %rcx         # loop counter i = 0
    
.L_loop:
    cmpq %rdi, %rcx         # i < n?
    jge .L_end
    
    addq (%rsi, %rcx, 8), %rax  # s += a[i]
    movq %rax, (%rdx, %rcx, 8)  # out[i] = s
    incq %rcx                     # i++
    jmp .L_loop
    
.L_end:
    ret
