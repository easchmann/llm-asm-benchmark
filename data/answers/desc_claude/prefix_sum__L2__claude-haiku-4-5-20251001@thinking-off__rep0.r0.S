.global prefix_sum
.text

prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    # We'll compute prefix sums iteratively
    # out[0] = a[0]
    # out[i] = out[i-1] + a[i]
    
    cmp $0, %rdi
    jle .done
    
    # Initialize: out[0] = a[0]
    mov (%rsi), %rax
    mov %rax, (%rdx)
    
    # If n == 1, we're done
    cmp $1, %rdi
    je .done
    
    # For i from 1 to n-1:
    mov $1, %rcx        # rcx = loop counter (i)
    mov %rax, %r8       # r8 = running sum = a[0]
    
.loop:
    cmp %rcx, %rdi
    jle .done
    
    # Load a[i]
    mov (%rsi,%rcx,8), %rax
    
    # Add to running sum
    add %rax, %r8
    
    # Store to out[i]
    mov %r8, (%rdx,%rcx,8)
    
    # Increment counter
    add $1, %rcx
    jmp .loop
    
.done:
    ret
