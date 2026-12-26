.globl prefix_sum
.text
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    testq %rdi, %rdi            # Check if n > 0 (guaranteed >= 1)
    jle .L_return
    
    xorq %rax, %rax             # rax = s = 0 (running sum)
    xorq %rcx, %rcx             # rcx = i = 0 (loop counter)
    
.L_loop:
    addq (%rsi, %rcx, 8), %rax  # s += a[i]
    movq %rax, (%rdx, %rcx, 8)  # out[i] = s
    incq %rcx                    # i++
    cmpq %rdi, %rcx             # compare i with n
    jl .L_loop                  # if i < n, continue loop
    
.L_return:
    ret
