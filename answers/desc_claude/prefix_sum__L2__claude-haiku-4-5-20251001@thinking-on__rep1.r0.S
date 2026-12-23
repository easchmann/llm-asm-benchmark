.text
.globl prefix_sum
prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array of longs)
    # rdx = out (pointer to output array of longs)
    
    xor rax, rax        # sum accumulator = 0
    xor rcx, rcx        # loop counter i = 0
    
loop:
    cmp rcx, rdi        # compare i with n
    jge done            # if i >= n, exit loop
    
    mov r8, [rsi + rcx*8]   # r8 = a[i]
    add rax, r8              # sum += a[i]
    mov [rdx + rcx*8], rax   # out[i] = sum
    
    inc rcx              # i++
    jmp loop
    
done:
    ret
