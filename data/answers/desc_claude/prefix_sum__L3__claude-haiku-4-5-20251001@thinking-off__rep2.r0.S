.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # Arguments (System V calling convention):
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Handle edge case: n <= 0
    cmp $0, %rdi
    jle .L_end
    
    # Initialize
    xor %rcx, %rcx          # rcx = index (i = 0)
    xor %r8, %r8            # r8 = running sum (sum = 0)
    
.L_loop:
    # Check if we've processed all elements
    cmp %rcx, %rdi
    jle .L_end
    
    # Load a[i]
    mov (%rsi, %rcx, 8), %r9    # r9 = a[i]
    
    # Add to running sum
    add %r9, %r8                # sum += a[i]
    
    # Store sum to out[i]
    mov %r8, (%rdx, %rcx, 8)    # out[i] = sum
    
    # Increment index
    inc %rcx
    
    # Continue loop
    jmp .L_loop
    
.L_end:
    ret
