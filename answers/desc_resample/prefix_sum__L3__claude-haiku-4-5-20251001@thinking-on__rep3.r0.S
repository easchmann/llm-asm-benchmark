.text
.globl prefix_sum

prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xorq %rax, %rax              # sum = 0
    
.loop:
    addq (%rsi), %rax            # sum += *a
    movq %rax, (%rdx)            # *out = sum
    
    addq $8, %rsi                # a++
    addq $8, %rdx                # out++
    decq %rdi                     # n--
    
    jnz .loop
    
    ret
