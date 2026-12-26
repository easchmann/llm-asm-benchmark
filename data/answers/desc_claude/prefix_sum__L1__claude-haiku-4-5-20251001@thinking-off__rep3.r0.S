.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    # We'll use a simple scalar approach for correctness
    # rax will hold the running sum
    # rcx will be the loop counter
    
    xorq %rax, %rax        # s = 0 (running sum)
    xorq %rcx, %rcx        # i = 0 (loop counter)
    
    cmpq $0, %rdi          # check if n <= 0
    jle .done
    
.loop:
    # Load a[i] into a temporary register
    movq (%rsi, %rcx, 8), %r8  # r8 = a[i]
    
    # Add to running sum
    addq %r8, %rax         # s = s + a[i]
    
    # Store result in out[i]
    movq %rax, (%rdx, %rcx, 8)  # out[i] = s
    
    # Increment counter
    incq %rcx              # i++
    
    # Check loop condition
    cmpq %rcx, %rdi        # compare i with n
    jg .loop               # if i < n, continue loop
    
.done:
    ret
