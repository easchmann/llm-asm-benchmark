.globl sort8
.text

sort8:
    # rdi = n (number of elements)
    # rsi = a (pointer to array)
    
    # Check if n <= 0
    test %rdi, %rdi
    jle .done
    
    xor %r8, %r8                # g = 0
    
.outer_loop:
    cmp %r8, %rdi               # if g >= n, exit
    jle .done
    
    lea (%rsi, %r8, 8), %r9     # r9 = a + g (pointer to v)
    
    xor %r10, %r10              # c = 0
    
.inner_loop:
    cmp $19, %r10
    jge .next_group
    
    # Get indices from NET table
    lea NET_data(%rip), %r11
    movzbl (%r11, %r10, 2), %eax    # first index (in eax)
    movzbl 1(%r11, %r10, 2), %edx   # second index (in edx)
    
    # Load values
    mov (%r9, %rax, 8), %rcx    # lo = v[first]
    mov (%r9, %rdx, 8), %r11    # hi = v[second]
    
    # Compare and swap
    cmp %r11, %rcx
    jle .no_swap
    
    mov %r11, (%r9, %rax, 8)    # v[first] = hi
    mov %rcx, (%r9, %rdx, 8)    # v[second] = lo
    
.no_swap:
    inc %r10
    jmp .inner_loop
    
.next_group:
    add $8, %r8
    jmp .outer_loop
    
.done:
    ret

.data
NET_data:
    .byte 0, 1,  2, 3,  4, 5,  6, 7,  0, 2,  1, 3,  4, 6,  5, 7
    .byte 1, 2,  5, 6,  0, 4,  3, 7,  1, 5,  2, 6,  1, 4,  3, 6
    .byte 2, 4,  3, 5,  3, 4
