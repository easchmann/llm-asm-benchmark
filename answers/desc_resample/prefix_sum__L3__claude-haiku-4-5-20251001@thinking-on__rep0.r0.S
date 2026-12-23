.globl prefix_sum
prefix_sum:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xor %r8, %r8        # r8 = sum (accumulator)
    xor %r9, %r9        # r9 = i (loop counter)
    
.loop:
    cmp %r9, %rdi       # if (i >= n)
    jge .done
    
    mov (%rsi, %r9, 8), %rax    # rax = a[i]
    add %rax, %r8               # sum += a[i]
    mov %r8, (%rdx, %r9, 8)     # out[i] = sum
    
    inc %r9             # i++
    jmp .loop
    
.done:
    ret
