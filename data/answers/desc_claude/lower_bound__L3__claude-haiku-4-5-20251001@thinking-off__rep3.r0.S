.globl lower_bound

lower_bound:
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output idx array)
    
    test rdx, rdx           # if q <= 0, return
    jle .done
    
    test rdi, rdi           # if n <= 0, return
    jle .done
    
    xor r9, r9              # r9 = loop counter for keys (i = 0)
    
.key_loop:
    cmp r9, rdx             # while i < q
    jge .done
    
    mov r10, [rcx + r9*8]   # r10 = keys[i]
    
    # Binary search for lower_bound of keys[i] in sorted array
    xor r11, r11            # left = 0
    mov r12, rdi            # right = n
    
.binary_search:
    cmp r11, r12            # while left < right
    jge .search_done
    
    mov r13, r11
    add r13, r12
    shr r13, 1              # mid = (left + right) >> 1
    
    mov rax, [rsi + r13*8]  # rax = sorted[mid]
    
    cmp rax, r10            # if sorted[mid] < keys[i]
    jge .update_right
    
    lea r11, [r13 + 1]      # left = mid + 1
    jmp .binary_search
    
.update_right:
    mov r12, r13            # right = mid
    jmp .binary_search
    
.search_done:
    mov [r8 + r9*8], r11    # idx[i] = left
    
    inc r9                  # i++
    jmp .key_loop
    
.done:
    ret
