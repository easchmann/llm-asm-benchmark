.globl prefix_sum
.text
prefix_sum:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = a (input array)
    # rdx = out (output array)
    
    xor rax, rax           # s = 0 (running sum accumulator)
    xor rcx, rcx           # i = 0 (loop counter)
    
.loop:
    add rax, [rsi + rcx*8] # s += a[i]
    mov [rdx + rcx*8], rax # out[i] = s
    
    inc rcx
    cmp rcx, rdi           # if i < n
    jl .loop
    
    ret
