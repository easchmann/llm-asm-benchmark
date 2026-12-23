.globl prefix_sum
.text
prefix_sum:
    # rdi = n
    # rsi = a (input array)
    # rdx = out (output array)
    
    xor %r8, %r8        # i = 0
    xor %r9, %r9        # sum = 0
    
.loop:
    cmp %r8, %rdi       # i < n?
    jbe .done
    
    addq (%rsi, %r8, 8), %r9    # sum += a[i]
    movq %r9, (%rdx, %r8, 8)    # out[i] = sum
    
    incq %r8            # i++
    jmp .loop
    
.done:
    ret
