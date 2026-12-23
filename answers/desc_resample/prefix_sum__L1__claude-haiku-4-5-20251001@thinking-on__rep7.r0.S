.globl prefix_sum
prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (input array)
    # rdx = out (output array)
    
    xor rax, rax         # s = 0 (accumulator for running sum)
    xor rcx, rcx         # i = 0 (loop counter)
    
.loop:
    add rax, [rsi + rcx*8]   # s += a[i]
    mov [rdx + rcx*8], rax   # out[i] = s
    
    inc rcx               # i++
    cmp rcx, rdi         # i < n?
    jl .loop
    
    ret
