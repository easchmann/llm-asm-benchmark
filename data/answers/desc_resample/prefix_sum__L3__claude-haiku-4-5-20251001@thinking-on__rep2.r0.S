.text
.globl prefix_sum

prefix_sum:
    # %rdi = n (number of elements, >= 1)
    # %rsi = a (pointer to input array)
    # %rdx = out (pointer to output array)
    
    xorq %rax, %rax         # sum = 0
    xorq %rcx, %rcx         # i = 0
    
.Lloop:
    movq (%rsi, %rcx, 8), %r8  # load a[i] into %r8
    addq %r8, %rax             # sum += a[i]
    movq %rax, (%rdx, %rcx, 8) # out[i] = sum
    incq %rcx                   # i++
    cmpq %rdi, %rcx             # compare i with n
    jl .Lloop                   # if i < n, continue loop
    
    ret
