.globl lower_bound
lower_bound:
    # rdi = n (size of sorted array)
    # rsi = sorted (pointer to array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    xor r9, r9              # r9 = t (key index counter)
    
loop_keys:
    cmp r9, rdx
    jge done
    
    # Load keys[t] into rax
    mov rax, [rcx + r9*8]
    
    # Binary search for lower_bound
    xor r10, r10            # r10 = left
    mov r11, rdi            # r11 = right (n)
    
binary_search:
    cmp r10, r11
    jge binary_search_done
    
    # Compute mid = (left + right) / 2
    mov r12, r10
    add r12, r11
    shr r12, 1
    
    # Load sorted[mid]
    mov r13, [rsi + r12*8]
    
    # Compare sorted[mid] with keys[t]
    cmp r13, rax
    jl update_left
    
    # sorted[mid] >= keys[t], search left half
    mov r11, r12            # right = mid
    jmp binary_search
    
update_left:
    # sorted[mid] < keys[t], search right half
    lea r10, [r12 + 1]      # left = mid + 1
    jmp binary_search
    
binary_search_done:
    # Store result: idx[t] = lower_bound position
    mov [r8 + r9*8], r10
    
    # Process next key
    inc r9
    jmp loop_keys
    
done:
    ret
