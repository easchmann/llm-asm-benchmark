.globl popcount
popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .Ldone
    
    # Initialize loop counter
    xor %rcx, %rcx
    
.Lloop:
    # Load a[i]
    movq (%rsi, %rcx, 8), %rax
    
    # Count the number of set bits in rax
    popcnt %rax, %rax
    
    # Store result in counts[i]
    movq %rax, (%rdx, %rcx, 8)
    
    # Increment counter
    incq %rcx
    
    # Check if done
    cmpq %rdi, %rcx
    jl .Lloop
    
.Ldone:
    ret
