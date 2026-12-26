.globl prefix_sum
prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    # Handle edge case (though n >= 1 is guaranteed)
    testq %rdi, %rdi
    jle .done
    
    # rax = running sum (accumulator), initialized to 0
    xorq %rax, %rax
    
    # rcx = loop counter (i), initialized to 0
    xorq %rcx, %rcx
    
.loop:
    # Check if i >= n
    cmpq %rdi, %rcx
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
