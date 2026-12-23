.globl prefix_sum
prefix_sum:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xorq %rax, %rax      # rax = running sum (initialized to 0)
    xorq %rcx, %rcx      # rcx = loop counter/index (i = 0)
    
loop:
    cmpq %rdi, %rcx      # compare index with n
    jge done             # if index >= n, exit loop
    
    addq (%rsi, %rcx, 8), %rax   # rax += a[i] (accumulate sum)
    movq %rax, (%rdx, %rcx, 8)   # out[i] = rax (store cumulative sum)
    
    incq %rcx            # i++
    jmp loop
    
done:
    ret
