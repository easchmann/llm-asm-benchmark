.globl popcount

.section .text
popcount:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    # Handle edge case: n <= 0
    test    %rdi, %rdi
    jle     .Lend
    
    xor     %rcx, %rcx          # rcx = loop counter (i = 0)
    
.Lloop:
    cmp     %rcx, %rdi          # compare i with n
    jle     .Lend
    
    # Load a[i] into rax
    mov     (%rsi, %rcx, 8), %rax
    
    # Count set bits using popcnt
    popcnt  %rax, %rax
    
    # Store result in counts[i]
    mov     %rax, (%rdx, %rcx, 8)
    
    # Increment counter and continue
    inc     %rcx
    jmp     .Lloop
    
.Lend:
    ret
