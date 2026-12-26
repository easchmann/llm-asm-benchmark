.globl lower_bound
lower_bound:
    # Arguments (System V x86-64):
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # Early exit if q == 0
    test rdx, rdx
    jz .done
    
    # r9 = loop counter for keys
    xor r9, r9
    
.loop_keys:
    # Check if processed all keys
    cmp r9, rdx
    jge .done
    
    # Load current key into rax
    mov rax, [rcx + r9*8]
    
    # Initialize binary search bounds
    xor r10, r10         # left = 0
    mov r11, rdi         # right = n
    
.binary_search:
    # Check termination: left >= right
    cmp r10, r11
    jge .binary_search_done
    
    # Calculate mid = (left + right) / 2
    mov rcx, r10
    add rcx, r11
    shr rcx, 1
    
    # Load sorted[mid]
    mov rdx, [rsi + rcx*8]
    
    # Compare sorted[mid] with key
    cmp rdx, rax
    jl .binary_search_left
    
    # sorted[mid] >= key: search left (move right = mid)
    mov r11, rcx
    jmp .binary_search
    
.binary_search_left:
    # sorted[mid] < key: search right (move left = mid + 1)
    lea r10, [rcx + 1]
    jmp .binary_search
    
.binary_search_done:
    # Store result: idx[i] = left
    mov [r8 + r9*8], r10
    
    # Next key
    inc r9
    jmp .loop_keys
    
.done:
    ret
