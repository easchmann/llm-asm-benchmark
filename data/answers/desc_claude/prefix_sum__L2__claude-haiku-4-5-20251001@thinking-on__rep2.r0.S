.globl prefix_sum

prefix_sum:
    # System V AMD64 calling convention:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Check if n <= 0
    test rdi, rdi
    jle .done
    
    # Initialize running sum to 0
    xor rax, rax
    
    # Initialize loop counter to 0
    xor rcx, rcx
    
.loop:
    # Load a[i] into r8
    mov r8, [rsi + rcx*8]
    
    # Add to running sum: sum += a[i]
    add rax, r8
    
    # Store sum to out[i]
    mov [rdx + rcx*8], rax
    
    # Increment loop counter
    inc rcx
    
    # Continue while i < n
    cmp rcx, rdi
    jl .loop
    
.done:
    ret
