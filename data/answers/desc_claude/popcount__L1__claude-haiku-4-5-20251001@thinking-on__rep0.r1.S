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
    
    # Load a[i]
    mov (%rsi,%rax,8), %rcx     # rcx = a[i]
    
    # Count set bits using Brian Kernighan's algorithm
    xor %r8, %r8                # r8 = 0 (bit count)
    
.popcount_loop:
    test %rcx, %rcx             # test if rcx == 0
    jz .popcount_done           # if rcx == 0, we're done
    
    mov %rcx, %r9               # r9 = rcx
    dec %r9                     # r9 = rcx - 1
    and %r9, %rcx               # rcx = rcx & (rcx - 1), clears lowest set bit
    inc %r8                     # count++
    jmp .popcount_loop
    
.popcount_done:
    # Store the count
    mov %r8, (%rdx,%rax,8)      # counts[i] = r8
    
    inc %rax                    # i++
    jmp .loop
    
.done:
    ret
