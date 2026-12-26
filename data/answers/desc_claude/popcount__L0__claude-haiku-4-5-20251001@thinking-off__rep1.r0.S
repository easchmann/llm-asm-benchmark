.globl popcount
.type popcount, @function

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    # Handle edge case: n <= 0
    cmp $0, %rdi
    jle .Ldone
    
    xor %rcx, %rcx          # rcx = i = 0
    
.Lloop:
    cmp %rcx, %rdi          # if (i >= n)
    jle .Ldone
    
    # Load a[i]
    mov (%rsi,%rcx,8), %r8  # r8 = a[i]
    
    # Count set bits in r8
    xor %r9, %r9            # r9 = c = 0
    
.Lwhile_loop:
    test %r8, %r8           # while (v)
    jz .Lwhile_done
    
    mov %r8, %r10
    dec %r10                # v - 1
    and %r10, %r8           # v &= v - 1
    inc %r9                 # c++
    jmp .Lwhile_loop
    
.Lwhile_done:
    # Store counts[i] = c
    mov %r9, (%rdx,%rcx,8)  # counts[i] = c
    
    inc %rcx                # i++
    jmp .Lloop
    
.Ldone:
    ret
