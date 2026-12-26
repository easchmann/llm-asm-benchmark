.globl prefix_sum
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xorq %rax, %rax         # s = 0 (accumulator for prefix sum)
    xorq %rcx, %rcx         # i = 0 (loop counter)
    
.loop:
    cmpq %rcx, %rdi         # compare: n - i
    jbe .done                # if n <= i, exit loop
    
    addq (%rsi, %rcx, 8), %rax  # s += a[i]
    movq %rax, (%rdx, %rcx, 8)  # out[i] = s
    
    incq %rcx                # i++
    jmp .loop
    
.done:
    ret
