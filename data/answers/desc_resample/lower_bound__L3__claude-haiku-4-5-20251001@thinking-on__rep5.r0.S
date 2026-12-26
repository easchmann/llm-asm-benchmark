.text
.globl lower_bound

lower_bound:
    # rdi = n (size of sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    push r12
    push r13
    
    xor r9, r9  # r9 = i (key index)
    
.loop_keys:
    cmp r9, rdx  # if i >= q
    jge .done
    
    # Load current key
    mov r10, [rcx + r9*8]  # r10 = keys[i]
    
    # Binary search initialization
    xor r11, r11  # r11 = left = 0
    mov rax, rdi  # rax = right = n
    
.binary_search:
    cmp r11, rax  # if left >= right
    jge .search_done
    
    # mid = (left + right) / 2
    mov r12, r11
    add r12, rax
    shr r12, 1   # r12 = mid
    
    # Load sorted[mid]
    mov r13, [rsi + r12*8]
    
    # Compare sorted[mid] with key
    cmp r13, r10
    jl .search_right  # if sorted[mid] < key
    
    # sorted[mid] >= key, search left
    mov rax, r12  # right = mid
    jmp .binary_search
    
.search_right:
    # sorted[mid] < key, search right
    lea r11, [r12 + 1]  # left = mid + 1
    jmp .binary_search
    
.search_done:
    # Store result
    mov [r8 + r9*8], r11  # idx[i] = r11
    
    inc r9  # i++
    jmp .loop_keys
    
.done:
    pop r13
    pop r12
    ret
