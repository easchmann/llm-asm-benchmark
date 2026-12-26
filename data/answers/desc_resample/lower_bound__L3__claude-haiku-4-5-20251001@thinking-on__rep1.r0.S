.text
.globl lower_bound

lower_bound:
    # Arguments (System V x86-64 ABI):
    # rdi = n (size of sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to result array)
    
    xor r9, r9          # r9 = i = 0 (query index)
    
.L_query_loop:
    cmp r9, rdx         # if i >= q
    jge .L_done         # exit outer loop
    
    # Load current key: keys[i]
    mov r10, [rcx + r9*8]
    
    # Binary search for lower_bound of key in sorted array
    xor r11, r11        # r11 = left = 0
    mov r12, rdi        # r12 = right = n
    
.L_binary_search:
    cmp r11, r12        # if left >= right
    jge .L_search_done  # exit binary search
    
    # Calculate mid = (left + right) / 2
    mov r13, r11
    add r13, r12
    shr r13, 1
    
    # Load sorted[mid]
    mov r14, [rsi + r13*8]
    
    # Compare sorted[mid] with key
    cmp r14, r10        # if sorted[mid] < key
    jge .L_else_branch
    
    # sorted[mid] < key: left = mid + 1
    lea r11, [r13 + 1]
    jmp .L_binary_search
    
.L_else_branch:
    # sorted[mid] >= key: right = mid
    mov r12, r13
    jmp .L_binary_search
    
.L_search_done:
    # Store result: idx[i] = left
    mov [r8 + r9*8], r11
    
    # Move to next query: i++
    inc r9
    jmp .L_query_loop
    
.L_done:
    ret
