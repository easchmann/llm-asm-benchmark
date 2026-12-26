.globl popcount
popcount:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array for output)
    
    xor     %rcx, %rcx      # i = 0
    
.loop:
    cmp     %rcx, %rdi      # if (i >= n)
    jge     .done
    
    mov     (%rsi, %rcx, 8), %rax  # load a[i]
    popcntq %rax, %rax              # count set bits using popcnt
    mov     %rax, (%rdx, %rcx, 8)  # store result in counts[i]
    
    inc     %rcx            # i++
    jmp     .loop
    
.done:
    ret
