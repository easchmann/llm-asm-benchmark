.text
.globl prefix_sum
prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array of longs)
    # rdx = out (pointer to output array of longs)
    
    xorq %rax, %rax        # sum accumulator = 0
    xorq %rcx, %rcx        # loop counter i = 0
    
loop:
    cmpq %rcx, %rdi        # compare i with n
    jle done               # if i >= n, exit loop
    
    movq (%rsi, %rcx, 8), %r8   # r8 = a[i]
    addq %r8, %rax              # sum += a[i]
    movq %rax, (%rdx, %rcx, 8)  # out[i] = sum
    
    incq %rcx              # i++
    jmp loop
    
done:
    ret
