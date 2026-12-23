.text
.globl histogram
histogram:
    # rdi = n (number of elements in data)
    # rsi = data (pointer to input array)
    # rdx = nbins (number of bins)
    # rcx = hist (pointer to output histogram)
    
    # Initialize hist to 0
    xor %r8, %r8              # r8 = i = 0
    xor %rax, %rax            # rax = 0
    
.Linit_loop:
    cmp %rdx, %r8             # if i >= nbins
    jge .Linit_done
    movq %rax, (%rcx, %r8, 8) # hist[i] = 0
    inc %r8
    jmp .Linit_loop
    
.Linit_done:
    # Iterate through data and count occurrences
    xor %r8, %r8              # r8 = i = 0
    
.Lcount_loop:
    cmp %rdi, %r8             # if i >= n
    jge .Lcount_done
    movq (%rsi, %r8, 8), %r9  # r9 = data[i]
    addq $1, (%rcx, %r9, 8)   # hist[data[i]]++
    inc %r8
    jmp .Lcount_loop
    
.Lcount_done:
    ret
