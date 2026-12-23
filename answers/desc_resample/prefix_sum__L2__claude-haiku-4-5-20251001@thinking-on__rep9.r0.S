.globl prefix_sum
prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    xor rax, rax           # Initialize accumulator (sum) to 0
    xor rcx, rcx           # Initialize loop counter (i) to 0
    
.loop:
    cmp rcx, rdi           # Compare loop counter with n
    jge .done              # If i >= n, exit loop
    
    add rax, [rsi + rcx*8] # sum += a[i] (each element is 8 bytes)
    mov [rdx + rcx*8], rax # out[i] = sum
    
    inc rcx                # Increment loop counter
    jmp .loop              # Continue loop
    
.done:
    ret                    # Return from function
