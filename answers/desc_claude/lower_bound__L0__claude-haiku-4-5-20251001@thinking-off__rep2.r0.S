.globl lower_bound

.text
lower_bound:
    # rdi = n (number of elements in sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # Handle edge case: q == 0
    test rdx, rdx
    jz .L_done
    
    # Initialize loop counter for queries
    xor r9, r9              # r9 = t (query index)
    
.L_query_loop:
    cmp r9, rdx
    jge .L_done
    
    # Get current key: keys[t]
    mov rax, [rcx + r9*8]   # rax = keys[t]
    
    # Binary search: lo = 0, hi = n
    xor r10, r10            # r10 = lo
    mov r11, rdi            # r11 = hi = n
    
.L_binary_search:
    cmp r10, r11
    jge .L_search_done
    
    # mid = lo + (hi - lo) / 2
    mov r12, r11
    sub r12, r10            # r12 = hi - lo
    shr r12, 1              # r12 = (hi - lo) / 2
    add r12, r10            # r12 = mid = lo + (hi - lo) / 2
    
    # Load sorted[mid]
    mov r13, [rsi + r12*8]  # r13 = sorted[mid]
    
    # Compare sorted[mid] < keys[t]
    cmp r13, rax
    jge .L_else_branch
    
    # if (sorted[mid] < keys[t])
    #     lo = mid + 1
    mov r10, r12
    inc r10                 # lo = mid + 1
    jmp .L_binary_search
    
.L_else_branch:
    # else
    #     hi = mid
    mov r11, r12            # hi = mid
    jmp .L_binary_search
    
.L_search_done:
    # Store idx[t] = lo
    mov [r8 + r9*8], r10
    
    # Increment query counter and continue
    inc r9
    jmp .L_query_loop
    
.L_done:
    ret
