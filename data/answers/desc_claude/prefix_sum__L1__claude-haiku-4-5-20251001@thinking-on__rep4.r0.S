.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xorq %r8, %r8           # r8 = running sum, initialized to 0
    xorq %rcx, %rcx         # rcx = loop index, initialized to 0
    
.L_loop:
    cmpq %rdi, %rcx         # compare index with n
    jge .L_done             # if index >= n, exit loop
    
    movq (%rsi, %rcx, 8), %r9   # r9 = a[index]
    addq %r9, %r8               # running_sum += a[index]
    movq %r8, (%rdx, %rcx, 8)   # out[index] = running_sum
    
    incq %rcx                # index++
    jmp .L_loop
    
.L_done:
    ret
