.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Handle edge case: n <= 0
    testq %rdi, %rdi
    jle .done
    
    # Initialize accumulator
    xorq %rax, %rax        # s = 0
    xorq %rcx, %rcx        # loop counter i = 0
    
.loop:
    cmpq %rcx, %rdi
    jge .done
    
    # Load a[i] and add to accumulator
    movq (%rsi, %rcx, 8), %r8   # r8 = a[i]
    addq %r8, %rax              # s = s + a[i]
    
    # Store s to out[i]
    movq %rax, (%rdx, %rcx, 8)  # out[i] = s
    
    # Increment counter
    incq %rcx
    jmp .loop
    
.done:
    ret
