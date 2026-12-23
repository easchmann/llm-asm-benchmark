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
    xor     %r8, %r8                # count = 0
    
.count_bits:
    test    %rax, %rax      # if (value == 0)
    jz      .count_done     # exit inner loop
    
    mov     %rax, %r9       # r9 = value
    dec     %r9             # r9 = value - 1
    and     %r9, %rax       # value &= (value - 1), removes lowest set bit
    inc     %r8             # count++
    jmp     .count_bits
    
.count_done:
    mov     %r8, (%rdx, %rcx, 8)  # store result in counts[i]
    
    inc     %rcx            # i++
    jmp     .loop
    
.done:
    ret
