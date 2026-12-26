.globl lower_bound

lower_bound:
    # rdi = n (size of sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output index array)
    
    push r12
    push r13
    
    mov r12, rdx         # r12 = q (preserve)
    mov r13, rcx         # r13 = keys (preserve)
    
    test r12, r12        # if q == 0
    jle .Ldone
    
    xor r9, r9           # r9 = key_index (loop counter)
    
.Lkey_loop:
    cmp r9, r12          # if key_index >= q
    jge .Ldone
    
    # Load current key
    mov rax, [r13 + r9*8]  # rax = keys[key_index]
    
    # Binary search: find first element >= key
    xor r10, r10         # r10 = left = 0
    mov r11, rdi         # r11 = right = n
    
.Lbinary_search:
    cmp r10, r11         # if left >= right
    jge .Lbinary_search_done
    
    # Compute mid = (left + right) / 2
    mov rdx, r10
    add rdx, r11
    shr rdx, 1           # rdx = mid
    
    # Load sorted[mid]
    mov rcx, [rsi + rdx*8]  # rcx = sorted[mid]
    
    # Compare sorted[mid] with key
    cmp rcx, rax         # if sorted[mid] < key
    jl .Lupdate_left
    
    # sorted[mid] >= key, so right = mid
    mov r11, rdx
    jmp .Lbinary_search
    
.Lupdate_left:
    # sorted[mid] < key, so left = mid + 1
    lea r10, [rdx + 1]
    jmp .Lbinary_search
    
.Lbinary_search_done:
    # r10 contains the lower bound position
    mov [r8 + r9*8], r10  # idx[key_index] = left
    
    # Next key
    inc r9
    jmp .Lkey_loop
    
.Ldone:
    pop r13
    pop r12
    ret
