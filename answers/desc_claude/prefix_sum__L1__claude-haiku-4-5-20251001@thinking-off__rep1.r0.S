.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Handle edge case: n <= 0
    test rdi, rdi
    jle .done
    
    # Initialize accumulator
    xor rax, rax        # s = 0
    xor rcx, rcx        # loop counter i = 0
    
.loop:
    cmp rcx, rdi
    jge .done
    
    # Load a[i] and add to accumulator
    mov r8, [rsi + rcx*8]   # r8 = a[i]
    add rax, r8             # s = s + a[i]
    
    # Store s to out[i]
    mov [rdx + rcx*8], rax  # out[i] = s
    
    # Increment counter
    inc rcx
    jmp .loop
    
.done:
    ret
