    .text
    .globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # Simple scalar implementation
    xor %rax, %rax              # running sum = 0
    test %rdi, %rdi
    jz .Ldone
    
.Lloop:
    movq (%rsi), %r9            # load a[i]
    addq %r9, %rax              # add to running sum
    movq %rax, (%rdx)           # store to out[i]
    addq $8, %rsi               # advance a pointer
    addq $8, %rdx               # advance out pointer
    dec %rdi                    # decrement counter
    jnz .Lloop
    
.Ldone:
    ret
