.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n
    # rsi = a (input array)
    # rdx = out (output array)
    
    # Handle n <= 0 (though problem states n >= 1)
    test    %rdi, %rdi
    jle     .done
    
    # Initialize running sum to 0
    xor     %rax, %rax        # rax = s (running sum)
    xor     %rcx, %rcx        # rcx = loop counter (i)
    
.loop:
    # Load a[i]
    mov     (%rsi, %rcx, 8), %r8
    
    # Add to running sum
    add     %r8, %rax
    
    # Store result in out[i]
    mov     %rax, (%rdx, %rcx, 8)
    
    # Increment counter
    inc     %rcx
    
    # Check if done
    cmp     %rcx, %rdi
    jg      .loop
    
.done:
    ret
