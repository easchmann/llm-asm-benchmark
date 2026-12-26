.globl prefix_sum
prefix_sum:
    xorq %rax, %rax     # rax = s = 0
    xorq %rcx, %rcx     # rcx = i = 0
    
.loop:
    movq (%rsi, %rcx, 8), %r8   # r8 = a[i]
    addq %r8, %rax              # s += a[i]
    movq %rax, (%rdx, %rcx, 8)  # out[i] = s
    
    incq %rcx
    cmpq %rdi, %rcx
    jl .loop
    
    ret
