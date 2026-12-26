.globl prefix_sum

.text
prefix_sum:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Return immediately if n <= 0
    cmp $0, %rdi
    jle .end
    
    xor %rax, %rax          # s = 0 (running sum)
    xor %rcx, %rcx          # i = 0 (loop counter)
    
.loop:
    cmp %rcx, %rdi           # compare i with n
    jle .end                 # if i >= n, exit loop
    
    # Load a[i]
    mov (%rsi, %rcx, 8), %r8 # r8 = a[i]
    
    # Update sum: s += a[i]
    add %r8, %rax
    
    # Store result: out[i] = s
    mov %rax, (%rdx, %rcx, 8)
    
    # Increment i
    inc %rcx
    jmp .loop
    
.end:
    ret
