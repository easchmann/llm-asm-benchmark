.globl prefix_sum
prefix_sum:
    xorq %rcx, %rcx        # rcx = 0 (index counter)
    xorq %rax, %rax        # rax = 0 (running sum)
    
.loop:
    addq (%rsi, %rcx, 8), %rax  # rax += a[i]
    movq %rax, (%rdx, %rcx, 8)  # out[i] = rax
    
    incq %rcx
    cmpq %rdi, %rcx
    jl .loop
    
    ret
