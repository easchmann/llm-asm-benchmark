.text
.globl popcount

popcount:
    # rdi = n (number of elements)
    # rsi = a (pointer to unsigned long array)
    # rdx = counts (pointer to long output array)
    
    xor %rax, %rax        # i = 0 (loop counter)
    
.loop:
    cmp %rdi, %rax        # compare i with n
    jge .done             # if i >= n, exit loop
    
    mov (%rsi, %rax, 8), %r8  # r8 = a[i]
    popcntq %r8, %r9          # r9 = popcount(a[i])
    
    mov %r9, (%rdx, %rax, 8)  # counts[i] = r9
    
    inc %rax              # i++
    jmp .loop
    
.done:
    ret
