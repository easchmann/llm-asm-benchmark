.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xor %rax, %rax              # rax = running sum (initially 0)
    xor %rcx, %rcx              # rcx = loop counter i (initially 0)

.loop:
    # Load a[i] into r8
    mov (%rsi, %rcx, 8), %r8
    
    # Accumulate: sum += a[i]
    add %r8, %rax
    
    # Store prefix sum to out[i]
    mov %rax, (%rdx, %rcx, 8)
    
    # Increment loop counter
    inc %rcx
    
    # Continue while i < n
    cmp %rdi, %rcx
    jl .loop
    
    ret
