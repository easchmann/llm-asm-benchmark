.globl prefix_sum

prefix_sum:
    # rdi = n
    # rsi = a (input array)
    # rdx = out (output array)
    
    # Handle edge case: n = 0 (though problem says n >= 1)
    test rdi, rdi
    jz .L_end
    
    # Initialize: out[0] = a[0]
    mov rax, [rsi]
    mov [rdx], rax
    
    # If n = 1, we're done
    cmp rdi, 1
    je .L_end
    
    # rax will hold the running sum
    # rdi = n
    # rsi = a
    # rdx = out
    # rcx = loop counter (starting from 1)
    
    mov rcx, 1
    
.L_loop:
    # Load a[rcx]
    mov r8, [rsi + rcx*8]
    
    # Add to running sum
    add rax, r8
    
    # Store to out[rcx]
    mov [rdx + rcx*8], rax
    
    # Increment counter
    inc rcx
    
    # Check if done
    cmp rcx, rdi
    jl .L_loop
    
.L_end:
    ret
