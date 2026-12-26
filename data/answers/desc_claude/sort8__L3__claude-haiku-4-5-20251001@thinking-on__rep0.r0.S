.globl sort8

sort8:
    # rdi = n (number of elements, multiple of 8)
    # rsi = a (pointer to array of long)
    
    test rdi, rdi
    jle .done
    
    xor r8, r8          # group index (in elements)
    
.next_group:
    cmp r8, rdi         # if group index >= n, done
    jge .done
    
    lea r9, [rsi + r8*8]  # address of current group
    
    # Bubble sort the 8 elements in this group
    xor r10, r10        # pass counter (0 to 6)
    
.next_pass:
    cmp r10, 7
    jge .group_done
    
    xor r11, r11        # element index (0 to ...)
    mov rcx, 7
    sub rcx, r10        # number of comparisons in this pass
    
.next_compare:
    cmp r11, rcx
    jge .next_pass_inc
    
    # Compare a[r8 + r11] and a[r8 + r11 + 1]
    mov rax, [r9 + r11*8]
    mov rbx, [r9 + r11*8 + 8]
    cmp rax, rbx
    jle .no_swap
    
    # Swap if out of order
    mov [r9 + r11*8], rbx
    mov [r9 + r11*8 + 8], rax
    
.no_swap:
    inc r11
    jmp .next_compare
    
.next_pass_inc:
    inc r10
    jmp .next_pass
    
.group_done:
    add r8, 8           # move to next group
    jmp .next_group
    
.done:
    ret
