.text
.globl prefix_sum
prefix_sum:
    # rdi = n
    # rsi = a (input array)
    # rdx = out (output array)
    
    xorq %rax, %rax         # sum = 0
    xorq %rcx, %rcx         # i = 0
    
.L_loop:
    cmpq %rdi, %rcx         # compare i to n
    jge .L_end              # jump if i >= n
    
    addq (%rsi,%rcx,8), %rax   # sum += a[i]
    movq %rax, (%rdx,%rcx,8)   # out[i] = sum
    
    incq %rcx
    jmp .L_loop
    
.L_end:
    ret
