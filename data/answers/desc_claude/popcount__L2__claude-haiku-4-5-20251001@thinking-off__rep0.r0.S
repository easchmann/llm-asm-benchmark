.globl popcount
.text

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    # Handle edge case where n <= 0
    cmp $0, %rdi
    jle .Ldone
    
    xor %rax, %rax      # rax = loop counter (i)
    
.Lloop:
    cmp %rax, %rdi
    jge .Ldone
    
    # Load a[i] into rcx
    mov (%rsi, %rax, 8), %rcx
    
    # Count bits using Brian Kernighan's algorithm (x & (x-1) removes rightmost set bit)
    xor %r8, %r8        # r8 = count
    
.Lbitcount:
    test %rcx, %rcx
    jz .Lbitcount_done
    
    # Remove rightmost set bit
    lea -1(%rcx), %r9
    and %r9, %rcx
    
    # Increment count
    inc %r8
    jmp .Lbitcount
    
.Lbitcount_done:
    # Store the count in counts[i]
    mov %r8, (%rdx, %rax, 8)
    
    # Increment loop counter
    inc %rax
    jmp .Lloop
    
.Ldone:
    ret
