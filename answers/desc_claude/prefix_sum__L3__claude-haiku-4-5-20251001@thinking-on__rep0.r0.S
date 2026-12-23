.globl prefix_sum
prefix_sum:
    # Arguments (System V x86-64 ABI):
    #   rdi = n
    #   rsi = a (input array)
    #   rdx = out (output array)
    
    xorq %rax, %rax        # running sum
    xorq %rcx, %rcx        # index counter
    
.L_loop:
    cmp %rdi, %rcx         # compare index with n
    jge .L_done            # exit if index >= n
    
    addq (%rsi, %rcx, 8), %rax   # add a[index] to running sum
    movq %rax, (%rdx, %rcx, 8)   # store sum to out[index]
    
    incq %rcx              # increment index
    jmp .L_loop
    
.L_done:
    ret
