.globl prefix_sum
prefix_sum:
    # Arguments:
    # rdi = n (number of elements)
    # rsi = a (input array)
    # rdx = out (output array)
    
    xor rax, rax        # rax = sum = 0
    xor rcx, rcx        # rcx = i = 0
    
.loop:
    cmp rcx, rdi        # if i >= n
    jge .done           # exit loop
    
    add rax, [rsi + rcx * 8]    # sum += a[i]
    mov [rdx + rcx * 8], rax    # out[i] = sum
    
    inc rcx              # i++
    jmp .loop
    
.done:
    ret
