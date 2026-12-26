.globl popcount
popcount:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array, output)
    
    xorl %ecx, %ecx      # i = 0 (loop counter in rcx)
    
.L_loop:
    movq (%rsi, %rcx, 8), %rax   # Load a[i] into rax
    popcntq %rax, %rax            # Count set bits in a[i], result in rax
    movq %rax, (%rdx, %rcx, 8)   # Store popcount result in counts[i]
    
    incq %rcx             # i++
    cmpq %rcx, %rdi       # Compare i with n
    jg .L_loop            # Jump if i < n, continue loop
    
    ret
