.globl popcount

popcount:
    # rdi = n (number of elements)
    # rsi = *a (pointer to unsigned long array)
    # rdx = *counts (pointer to long array for output)
    
    test    %rdi, %rdi
    jle     .Ldone
    
    xor     %rcx, %rcx        # rcx = i (loop counter)
    
.Lloop:
    cmp     %rcx, %rdi
    jge     .Ldone
    
    # Load a[i] and count bits using POPCNT
    mov     (%rsi,%rcx,8), %rax
    popcntq %rax, %rax
    
    # Store result in counts[i]
    mov     %rax, (%rdx,%rcx,8)
    
    # Increment counter and continue
    inc     %rcx
    jmp     .Lloop
    
.Ldone:
    ret
