.text
.globl popcount
popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to input array of unsigned long)
    # rdx = counts (pointer to output array of long)
    
    xor %rcx, %rcx      # rcx = 0, loop counter
    
.loop:
    cmp %rcx, %rdi      # compare loop counter with n
    jle .done           # if n <= rcx, exit loop
    
    movq (%rsi, %rcx, 8), %rax  # load a[rcx] into rax
    popcntq %rax, %rax          # count set bits in rax
    movq %rax, (%rdx, %rcx, 8)  # store count in counts[rcx]
    
    inc %rcx            # increment loop counter
    jmp .loop
    
.done:
    ret
