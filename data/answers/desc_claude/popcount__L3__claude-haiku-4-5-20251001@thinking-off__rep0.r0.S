.globl popcount

popcount:
    # Arguments (System V calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    # Handle edge case: n <= 0
    test rdi, rdi
    jle .done
    
    xor r8, r8              # r8 = loop counter
    
.loop:
    # Load element from a[r8]
    mov rax, [rsi + r8*8]   # rax = a[r8]
    
    # Count set bits using POPCNT instruction
    popcnt rax, rax         # rax = popcount(a[r8])
    
    # Store result in counts[r8]
    mov [rdx + r8*8], rax   # counts[r8] = rax
    
    # Increment loop counter
    inc r8
    cmp r8, rdi
    jl .loop
    
.done:
    ret
