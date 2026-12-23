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
    
    # Count bits using Brian Kernighan's algorithm
    xor     %r8, %r8            # r8 = count (initialize to 0)
    
.L_bitloop:
    test    %rax, %rax          # Check if rax is 0
    jz      .L_store
    
    # x = x & (x - 1) removes the lowest set bit
    lea     -1(%rax), %r9       # r9 = rax - 1
    and     %r9, %rax           # rax = rax & (rax - 1)
    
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
