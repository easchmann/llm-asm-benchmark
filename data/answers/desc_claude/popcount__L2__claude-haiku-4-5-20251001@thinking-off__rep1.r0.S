.globl popcount
.type popcount, @function

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    # Handle edge case: n <= 0
    test rdi, rdi
    jle .done
    
    xor rcx, rcx            # rcx = loop counter (i)
    
.loop:
    cmp rcx, rdi
    jge .done
    
    # Load a[i] into rax
    mov rax, [rsi + rcx*8]
    
    # Count the number of set bits using POPCNT
    popcnt rax, rax
    
    # Store result in counts[i]
    mov [rdx + rcx*8], rax
    
    # Increment counter and continue
    inc rcx
    jmp .loop
    
.done:
    ret
