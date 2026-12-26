.globl sort8
sort8:
    # rdi = n, rsi = a
    # Sort n elements in groups of 8
    
    xor %r8d, %r8d              # r8 = current element index
    
.group_loop:
    cmp %rdi, %r8
    jge .all_done
    
    lea (%rsi, %r8, 8), %r9     # r9 = address of current group
    
    # Bubble sort 8 elements at r9
    xor %r10d, %r10d            # r10 = outer loop counter
    
.bubble_outer:
    cmp $8, %r10
    jge .bubble_done
    
    xor %r11d, %r11d            # r11 = inner loop counter
    mov $8, %rax
    sub %r10, %rax
    sub $1, %rax                # rax = 8 - r10 - 1 (iterations needed)
    
.bubble_inner:
    cmp %rax, %r11
    jge .bubble_inner_done
    
    # Load two adjacent elements
    mov (%r9, %r11, 8), %rcx    # rcx = a[r11]
    mov 8(%r9, %r11, 8), %rdx   # rdx = a[r11+1]
    
    # Compare and swap if out of order
    cmp %rdx, %rcx
    jle .no_swap_needed
    
    # Swap if a[r11] > a[r11+1]
    mov %rdx, (%r9, %r11, 8)
    mov %rcx, 8(%r9, %r11, 8)
    
.no_swap_needed:
    inc %r11
    jmp .bubble_inner
    
.bubble_inner_done:
    inc %r10
    jmp .bubble_outer
    
.bubble_done:
    add $8, %r8
    jmp .group_loop
    
.all_done:
    ret
