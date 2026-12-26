.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # We'll use a simple scalar approach for correctness
    # rax = running sum
    # rcx = loop counter
    
    xor %rax, %rax          # s = 0
    xor %rcx, %rcx          # i = 0
    
    cmp %rcx, %rdi           # if i >= n, exit loop
    jle .Lend
    
.Lloop:
    # Load a[i]
    mov (%rsi, %rcx, 8), %r8 # r8 = a[i]
    
    # Add to running sum
    add %r8, %rax            # s += a[i]
    
    # Store to out[i]
    mov %rax, (%rdx, %rcx, 8) # out[i] = s
    
    # Increment counter
    inc %rcx                  # i++
    
    # Check loop condition
    cmp %rcx, %rdi            # if i < n, continue
    jg .Lloop
    
.Lend:
    ret
