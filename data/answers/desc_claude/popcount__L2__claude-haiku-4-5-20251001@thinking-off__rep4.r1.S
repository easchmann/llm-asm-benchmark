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
    
    # Load a[i]
    mov     (%rsi,%rcx,8), %rax
    
    # Count bits using Brian Kernighan's algorithm
    xor     %r8, %r8          # r8 = count
    
.Lbitcount:
    test    %rax, %rax
    jz      .Lbitcount_done
    
    # x = x - 1 removes the lowest set bit
    mov     %rax, %r9
    dec     %r9
    and     %r9, %rax
    
    # Increment count
    inc     %r8
    
    jmp     .Lbitcount
    
.Lbitcount_done:
    # Store result in counts[i]
    mov     %r8, (%rdx,%rcx,8)
    
    # Increment counter and continue
    inc     %rcx
    jmp     .Lloop
    
.Ldone:
    ret
