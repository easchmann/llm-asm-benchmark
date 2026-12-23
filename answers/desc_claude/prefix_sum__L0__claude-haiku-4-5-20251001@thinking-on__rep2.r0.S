.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    xor %r8, %r8        # r8 = running sum (s)
    xor %rcx, %rcx      # rcx = loop index (i)
    
.loop:
    cmp %rcx, %rdi      # compare i with n
    jbe .done           # jump if i >= n
    
    mov (%rsi, %rcx, 8), %r9    # r9 = a[i]
    add %r9, %r8                # s += a[i]
    mov %r8, (%rdx, %rcx, 8)    # out[i] = s
    
    inc %rcx             # i++
    jmp .loop
    
.done:
    ret
