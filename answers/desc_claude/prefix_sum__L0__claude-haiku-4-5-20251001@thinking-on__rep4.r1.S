.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xorq %rax, %rax        # sum = 0
    xorq %rcx, %rcx        # i = 0
    
.L_loop:
    addq (%rsi, %rcx, 8), %rax  # sum += a[i]
    movq %rax, (%rdx, %rcx, 8)  # out[i] = sum
    
    incq %rcx
    cmpq %rdi, %rcx
    jl .L_loop
    
    ret
