.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xor rax, rax        # sum = 0
    xor rcx, rcx        # i = 0
    
.L_loop:
    add rax, [rsi + rcx*8]  # sum += a[i]
    mov [rdx + rcx*8], rax  # out[i] = sum
    
    inc rcx
    cmp rcx, rdi
    jl .L_loop
    
    ret
