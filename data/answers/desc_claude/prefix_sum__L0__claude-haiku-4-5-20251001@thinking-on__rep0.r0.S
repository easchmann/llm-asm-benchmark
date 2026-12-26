.text
.globl prefix_sum

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # rax = running sum, rcx = loop counter
    
    xorq %rax, %rax
    xorq %rcx, %rcx
    
.loop:
    addq (%rsi, %rcx, 8), %rax
    movq %rax, (%rdx, %rcx, 8)
    incq %rcx
    cmpq %rdi, %rcx
    jl .loop
    
    ret
