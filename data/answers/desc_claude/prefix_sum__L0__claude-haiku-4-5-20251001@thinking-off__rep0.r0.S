.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    # Check if n <= 0
    cmp $0, %rdi
    jle .done
    
    # Initialize sum to 0
    xor %rax, %rax          # rax = running sum (s = 0)
    xor %rcx, %rcx          # rcx = loop counter (i = 0)
    
.loop:
    # Check if we've processed all elements
    cmp %rcx, %rdi
    jle .done
    
    # Load a[i] and add to sum
    mov (%rsi, %rcx, 8), %r8  # r8 = a[i]
    add %r8, %rax             # s += a[i]
    
    # Store sum to out[i]
    mov %rax, (%rdx, %rcx, 8) # out[i] = s
    
    # Increment counter
    inc %rcx
    jmp .loop
    
.done:
    ret
