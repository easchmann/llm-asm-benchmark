.globl prefix_sum
prefix_sum:
    xorq %rax, %rax     # rax = 0 (prefix sum accumulator)
    xorq %rcx, %rcx     # rcx = 0 (loop counter)
    
.loop:
    addq (%rsi, %rcx, 8), %rax  # rax += a[rcx]
    movq %rax, (%rdx, %rcx, 8)  # out[rcx] = rax
    incq %rcx           # rcx++
    cmpq %rdi, %rcx     # compare rcx with n
    jl .loop            # if rcx < n, continue
    ret
