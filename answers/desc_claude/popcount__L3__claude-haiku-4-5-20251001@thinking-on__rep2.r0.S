.section .text
.globl popcount

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to input array)
    # rdx = counts (pointer to output array)
    
    test %rdi, %rdi
    jle .done
    
    xor %rcx, %rcx              # loop counter = 0
    
.loop:
    cmp %rcx, %rdi              # compare counter with n
    jge .done                   # exit loop if counter >= n
    
    movq (%rsi, %rcx, 8), %rax  # load a[counter]
    popcntq %rax, %rax          # count set bits in rax
    movq %rax, (%rdx, %rcx, 8)  # store result in counts[counter]
    
    incq %rcx                   # increment counter
    jmp .loop
    
.done:
    ret
