.globl prefix_sum
prefix_sum:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    xor rax, rax        # rax = running sum (initially 0)
    xor rcx, rcx        # rcx = loop counter (initially 0)
    
.L_loop:
    add rax, [rsi + rcx*8]  # running sum += a[i]
    mov [rdx + rcx*8], rax  # out[i] = running sum
    inc rcx              # increment counter
    cmp rcx, rdi         # compare with n
    jl .L_loop           # loop if i < n
    
    ret
