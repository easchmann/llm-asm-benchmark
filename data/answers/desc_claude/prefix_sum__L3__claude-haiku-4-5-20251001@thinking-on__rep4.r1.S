.globl prefix_sum
prefix_sum:
    testq %rdi, %rdi
    jz done
    
    xorq %rax, %rax     # running sum
    xorq %rcx, %rcx     # counter
    
loop:
    cmpq %rcx, %rdi
    jle done
    
    movq (%rsi, %rcx, 8), %r8  # load a[rcx]
    addq %r8, %rax             # add to running sum
    movq %rax, (%rdx, %rcx, 8) # store to out[rcx]
    
    incq %rcx
    jmp loop
    
done:
    ret
