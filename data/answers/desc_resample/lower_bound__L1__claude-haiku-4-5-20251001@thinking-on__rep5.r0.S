.globl lower_bound
.align 16
lower_bound:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in sorted array)
    # rsi = sorted (pointer to sorted array of longs)
    # rdx = q (number of queries)
    # rcx = keys (pointer to query keys)
    # r8 = idx (pointer to output array)
    
    # Local registers:
    # r9 = query index (t)
    # r10 = current query key
    # r11 = left bound for binary search
    # r12 = right bound for binary search
    # r13 = mid point for binary search
    # r14 = sorted[mid]
    
    xor r9, r9              # t = 0
    
.query_loop:
    cmp r9, rdx             # if (t >= q) goto done
    jge .done
    
    # Get keys[t]
    mov r10, [rcx + r9*8]
    
    # Initialize binary search
    xor r11, r11            # left = 0
    mov r12, rdi            # right = n
    
.binary_search:
    cmp r11, r12            # if (left >= right) goto search_done
    jge .search_done
    
    # Calculate mid = (left + right) >> 1
    mov r13, r11
    add r13, r12
    shr r13, 1
    
    # Load sorted[mid]
    mov r14, [rsi + r13*8]
    
    # If sorted[mid] < keys[t], search right; else search left
    cmp r14, r10
    jl .search_right
    
    # sorted[mid] >= keys[t], search left half
    mov r12, r13            # right = mid
    jmp .binary_search
    
.search_right:
    # sorted[mid] < keys[t], search right half
    lea r11, [r13 + 1]      # left = mid + 1
    jmp .binary_search
    
.search_done:
    # Store result: idx[t] = r11 (the lower bound)
    mov [r8 + r9*8], r11
    
    # Move to next query
    inc r9
    jmp .query_loop
    
.done:
    ret
