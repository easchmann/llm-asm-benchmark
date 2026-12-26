.globl popcount
popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to output long array)
    
    xor %rcx, %rcx              # i = 0
    
.Lloop:
    cmp %rcx, %rdi
    jge .Lend
    
    mov (%rsi, %rcx, 8), %rax   # load a[i]
    popcntq %rax, %rax          # rax = popcount(rax)
    mov %rax, (%rdx, %rcx, 8)   # counts[i] = rax
    
    inc %rcx
    jmp .Lloop
    
.Lend:
    ret
