.globl prefix_sum

.text
prefix_sum:
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    test %rdi, %rdi
    jz .done
    
    xor %rax, %rax        # running sum
    xor %rcx, %rcx        # loop counter (i)
    
.loop:
    movq (%rsi, %rcx, 8), %r8  # load a[i]
    addq %r8, %rax             # add to running sum
    movq %rax, (%rdx, %rcx, 8) # store sum to out[i]
    
    incq %rcx              # i++
    cmp %rcx, %rdi         # compare i with n
    jg .loop               # continue if i < n
    
.done:
    ret
