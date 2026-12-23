.globl popcount

.section .text
popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    test    %rdi, %rdi          # Check if n <= 0
    jle     .L_done
    
    xor     %rcx, %rcx          # rcx = loop counter (i = 0)
    
.L_loop:
    cmp     %rcx, %rdi          # Compare i with n
    jge     .L_done
    
    # Load a[i] into rax
    mov     (%rsi, %rcx, 8), %rax
    
    # Count bits using the parallel bit counting method
    # This works on any x86-64 without special instructions
    xor     %r8, %r8            # r8 will hold the count
    
.L_bitloop:
    test    %rax, %rax          # Check if rax is 0
    jz      .L_store
    
    # Brian Kernighan's algorithm: x = x & (x - 1) removes the lowest set bit
    mov     %rax, %r9
    dec     %r9
    and     %r9, %rax
    
    inc     %r8                 # Increment count
    jmp     .L_bitloop
    
.L_store:
    # Store result in counts[i]
    mov     %r8, (%rdx, %rcx, 8)
    
    # Increment loop counter
    inc     %rcx
    jmp     .L_loop
    
.L_done:
    ret
