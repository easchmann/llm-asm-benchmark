.text
.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xorq %rax, %rax     # sum = 0
    xorq %rcx, %rcx     # i = 0
    
.loop:
    cmpq %rdi, %rcx     # compare i with n
    jge .done           # if i >= n, exit loop
    
    addq (%rsi, %rcx, 8), %rax   # sum += a[i]
    movq %rax, (%rdx, %rcx, 8)   # out[i] = sum
    
    incq %rcx           # i++
    jmp .loop
    
.done:
    ret
