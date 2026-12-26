.section .text
.globl lower_bound

lower_bound:
    # Arguments:
    # rdi = n (number of elements in sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # We'll implement binary search for each query
    # Loop through each query
    xor r9, r9              # r9 = query index t
    
.query_loop:
    cmp r9, rdx             # if t >= q, we're done
    jge .done
    
    # Load keys[t]
    mov r10, [rcx + r9*8]   # r10 = keys[t]
    
    # Binary search in sorted array for keys[t]
    # left = 0, right = n
    xor r11, r11            # r11 = left
    mov r12, rdi            # r12 = right
    
.binary_search:
    cmp r11, r12            # if left >= right, we found the position
    jge .search_done
    
    # mid = (left + right) / 2
    mov r13, r11
    add r13, r12
    shr r13, 1              # r13 = mid
    
    # Load sorted[mid]
    mov r14, [rsi + r13*8]  # r14 = sorted[mid]
    
    # Compare sorted[mid] with keys[t]
    cmp r14, r10            # if sorted[mid] >= keys[t]
    jge .search_left
    
    # sorted[mid] < keys[t], search right
    mov r11, r13
    add r11, 1              # left = mid + 1
    jmp .binary_search
    
.search_left:
    # sorted[mid] >= keys[t], search left
    mov r12, r13            # right = mid
    jmp .binary_search
    
.search_done:
    # r11 now contains the result (smallest i such that sorted[i] >= keys[t] or n)
    mov [r8 + r9*8], r11    # idx[t] = r11
    
    # Move to next query
    add r9, 1
    jmp .query_loop
    
.done:
    ret
