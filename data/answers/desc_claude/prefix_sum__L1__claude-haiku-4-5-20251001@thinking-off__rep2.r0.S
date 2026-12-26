.globl prefix_sum

.text
prefix_sum:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    # We'll compute prefix sum sequentially
    # rax will hold the running sum
    # rcx will be the loop counter
    
    xorq %rax, %rax          # s = 0 (running sum)
    xorq %rcx, %rcx          # i = 0 (loop counter)
    
    cmpq $0, %rdi            # check if n <= 0
    jle .done
    
.loop:
    # Load a[i]
    movq (%rsi, %rcx, 8), %r8  # r8 = a[i]
    
    # Add to running sum
    addq %r8, %rax           # s += a[i]
    
    # Store s to out[i]
    movq %rax, (%rdx, %rcx, 8)  # out[i] = s
    
    # Increment loop counter
    incq %rcx
    
    # Check if done
    cmpq %rcx, %rdi
    jg .loop
    
.done:
    ret
