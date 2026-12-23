.globl prefix_sum
prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Initialize sum to 0 in rax
    xorq %rax, %rax
    
    # Initialize loop counter to 0 in rcx
    xorq %rcx, %rcx
    
.loop:
    # Compare counter with n
    cmpq %rdi, %rcx
    # Exit if counter >= n
    jge .done
    
    # sum += a[i]
    addq (%rsi,%rcx,8), %rax
    
    # out[i] = sum
    movq %rax, (%rdx,%rcx,8)
    
    # i++
    incq %rcx
    
    # Continue loop
    jmp .loop
    
.done:
    ret
