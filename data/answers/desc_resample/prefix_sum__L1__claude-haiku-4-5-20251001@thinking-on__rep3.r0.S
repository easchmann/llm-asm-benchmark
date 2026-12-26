.globl prefix_sum
.text

prefix_sum:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = a (input array pointer)
    # rdx = out (output array pointer)
    
    xorq %rax, %rax             # accumulator = 0
    xorq %rcx, %rcx             # loop counter = 0
    
.loop:
    cmpq %rcx, %rdi             # compare counter with n
    jge .done                    # if counter >= n, exit loop
    
    addq (%rsi, %rcx, 8), %rax  # accumulator += a[counter]
    movq %rax, (%rdx, %rcx, 8)  # out[counter] = accumulator
    
    incq %rcx                    # counter++
    jmp .loop
    
.done:
    ret
