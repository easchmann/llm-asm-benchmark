.globl prefix_sum
prefix_sum:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Handle edge case: n <= 0
    cmpq $0, %rdi
    jle .Ldone
    
    # Initialize: out[0] = a[0]
    movq (%rsi), %rax
    movq %rax, (%rdx)
    
    # If n == 1, we're done
    cmpq $1, %rdi
    jle .Ldone
    
    # Initialize loop counter: rcx = 1
    # rax holds the running sum (out[i-1])
    movq $1, %rcx
    
.Lloop:
    # Check if rcx >= n
    cmpq %rdi, %rcx
    jge .Ldone
    
    # Add a[rcx] to the running sum in rax
    addq (%rsi, %rcx, 8), %rax
    # Store the result in out[rcx]
    movq %rax, (%rdx, %rcx, 8)
    
    # Increment loop counter
    incq %rcx
    jmp .Lloop
    
.Ldone:
    ret
