.globl prefix_sum
prefix_sum:
    # rdi = n
    # rsi = a (pointer to input array)
    # rdx = out (pointer to output array)
    
    xorq %r8, %r8        # s = 0 (accumulator)
    xorq %rcx, %rcx      # i = 0 (loop counter)
    
.L_loop:
    cmpq %rdi, %rcx      # compare i with n
    jge .L_done          # if i >= n, jump to done
    
    addq (%rsi, %rcx, 8), %r8      # r8 += a[i]
    movq %r8, (%rdx, %rcx, 8)      # out[i] = r8
    
    incq %rcx            # i++
    jmp .L_loop          # jump back to loop start
    
.L_done:
    ret
