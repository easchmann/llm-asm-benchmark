.globl prefix_sum
prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    xor rax, rax        # rax = s = 0 (running sum accumulator)
    xor rcx, rcx        # rcx = i = 0 (loop counter)
    
.loop:
    cmp rcx, rdi        # compare i with n
    jge .done           # if i >= n, exit loop
    
    add rax, [rsi + rcx*8]   # s += a[i]
    mov [rdx + rcx*8], rax   # out[i] = s
    
    inc rcx              # i++
    jmp .loop
    
.done:
    ret
