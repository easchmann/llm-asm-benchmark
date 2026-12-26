.section .text
.globl popcount
.type popcount, @function
popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long array, output)
    
    xor %rax, %rax              # rax = 0 (loop counter i)
    
.loop:
    cmp %rax, %rdi              # compare i with n
    jge .done                   # if i >= n, exit loop
    
    # Load a[i], count set bits, store in counts[i]
    mov (%rsi,%rax,8), %rcx     # rcx = a[i]
    popcntq %rcx, %rcx          # rcx = number of 1-bits in a[i]
    mov %rcx, (%rdx,%rax,8)     # counts[i] = rcx
    
    inc %rax                    # i++
    jmp .loop
    
.done:
    ret
