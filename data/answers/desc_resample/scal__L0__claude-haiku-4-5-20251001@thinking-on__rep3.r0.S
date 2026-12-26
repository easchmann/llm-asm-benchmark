.globl scal
scal:
    # rdi = n (number of elements)
    # xmm0 = a (scalar, double)
    # rsi = x (pointer to array of doubles)
    
    test %rdi, %rdi
    jle .done
    
    # Duplicate the scalar to [a, a] using shufpd
    # Immediate $0 selects element 0 from both operands
    shufpd $0, %xmm0, %xmm0
    
    # Calculate number of complete pairs
    mov %rdi, %rcx
    shr $1, %rcx           # rcx = n / 2
    
    xor %rax, %rax         # index = 0
    
    test %rcx, %rcx
    jz .tail
    
    # Main loop: process 2 doubles at a time
.loop2:
    movupd (%rsi, %rax, 8), %xmm1   # Load x[i] and x[i+1]
    mulpd %xmm0, %xmm1              # Multiply by [a, a]
    movupd %xmm1, (%rsi, %rax, 8)   # Store result
    
    add $2, %rax
    cmp %rcx, %rax
    jl .loop2
    
    # Handle remaining element if n is odd
.tail:
    cmp %rdi, %rax
    jge .done
    
    movsd (%rsi, %rax, 8), %xmm1    # Load x[n-1]
    mulsd %xmm0, %xmm1              # Multiply by scalar
    movsd %xmm1, (%rsi, %rax, 8)    # Store result
    
.done:
    ret
