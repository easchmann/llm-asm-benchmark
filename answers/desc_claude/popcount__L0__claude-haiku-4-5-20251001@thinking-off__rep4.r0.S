.globl popcount
.text
popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = counts (pointer to output array)
    
    # Handle edge case: n <= 0
    cmp $0, %rdi
    jle .L_done
    
    xor %rcx, %rcx          # rcx = loop counter (i = 0)
    
.L_loop:
    cmp %rcx, %rdi          # while i < n
    jle .L_done
    
    # Load a[i]
    mov (%rsi, %rcx, 8), %rax   # rax = a[i] (64-bit unsigned long)
    
    # Count set bits using Brian Kernighan's algorithm
    xor %r8, %r8            # r8 = count = 0
    
.L_count_loop:
    test %rax, %rax         # while (v != 0)
    jz .L_count_done
    
    # v &= v - 1 (clear the lowest set bit)
    mov %rax, %r9
    dec %r9
    and %r9, %rax
    
    # Increment count
    inc %r8
    
    jmp .L_count_loop
    
.L_count_done:
    # Store counts[i] = c
    mov %r8, (%rdx, %rcx, 8)    # counts[i] = r8
    
    # Move to next element
    inc %rcx
    jmp .L_loop
    
.L_done:
    ret
