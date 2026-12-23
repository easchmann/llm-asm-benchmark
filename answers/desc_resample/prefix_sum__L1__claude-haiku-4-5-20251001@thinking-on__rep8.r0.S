.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array)
    # rdx = out (output array)
    
    xor %rax, %rax       # accumulator = 0
    xor %rcx, %rcx       # index = 0
    
.loop:
    cmp %rcx, %rdi       # compare index with n
    jle .done            # if index >= n, we're done
    
    add (%rsi,%rcx,8), %rax    # accumulator += a[index]
    mov %rax, (%rdx,%rcx,8)    # out[index] = accumulator
    
    inc %rcx              # index++
    jmp .loop
    
.done:
    ret
