.text
.globl prefix_sum

prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array)
    # rdx = out (output array)
    
    # We use:
    # rax = running sum
    # rcx = loop counter (i)
    
    xorq %rax, %rax     # sum = 0
    xorq %rcx, %rcx     # i = 0
    
loop:
    addq (%rsi, %rcx, 8), %rax   # sum += a[i]
    movq %rax, (%rdx, %rcx, 8)   # out[i] = sum
    incq %rcx                     # i++
    cmpq %rcx, %rdi               # compare i with n
    jl loop                       # if i < n, continue loop
    
    ret
