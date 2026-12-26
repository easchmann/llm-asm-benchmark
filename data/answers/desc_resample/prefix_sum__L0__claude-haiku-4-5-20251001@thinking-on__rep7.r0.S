.globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # r8 = sum, r9 = i, r10 = temporary
    
    xor %r8, %r8            # sum = 0
    xor %r9, %r9            # i = 0
    
.loop:
    movq (%rsi, %r9, 8), %r10   # temp = a[i]
    addq %r10, %r8              # sum += temp
    movq %r8, (%rdx, %r9, 8)    # out[i] = sum
    addq $1, %r9                # i++
    cmpq %r9, %rdi              # compare i with n
    jg .loop                    # if i < n, continue loop
    ret
