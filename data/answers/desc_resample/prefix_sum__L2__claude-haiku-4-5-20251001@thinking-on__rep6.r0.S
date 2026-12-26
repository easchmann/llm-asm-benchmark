.text
.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    xorq %rax, %rax         # sum = 0
    xorq %rcx, %rcx         # i = 0
    
.loop:
    cmpq %rcx, %rdi         # compare n with i
    jle .done               # if n <= i, exit loop
    
    addq (%rsi,%rcx,8), %rax  # sum += a[i]
    movq %rax, (%rdx,%rcx,8)  # out[i] = sum
    incq %rcx               # i++
    jmp .loop
    
.done:
    ret
