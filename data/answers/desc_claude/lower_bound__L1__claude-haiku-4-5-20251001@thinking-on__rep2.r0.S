.globl lower_bound
.text

lower_bound:
    # rdi = n (number of elements in sorted)
    # rsi = sorted pointer
    # rdx = q (number of queries)
    # rcx = keys pointer
    # r8 = idx pointer (output)
    
    xor r9, r9          # r9 = query index (t)
    
.query_loop:
    cmp r9, rdx
    jge .done
    
    # Load keys[t]
    mov rax, [rcx + r9*8]
    
    # Binary search for lower_bound
    xor r10, r10        # left = 0
    mov r11, rdi        # right = n
    
.binary_search:
    cmp r10, r11
    jge .search_done
    
    # Calculate mid = (left + right) / 2
    mov r12, r10
    add r12, r11
    shr r12, 1
    
    # Load sorted[mid]
    mov r13, [rsi + r12*8]
    
    # Compare sorted[mid] with keys[t]
    cmp r13, rax
    jge .go_left
    
    # sorted[mid] < keys[t], search right half
    lea r10, [r12 + 1]
    jmp .binary_search
    
.go_left:
    # sorted[mid] >= keys[t], search left half (including mid)
    mov r11, r12
    jmp .binary_search
    
.search_done:
    # Store the result
    mov [r8 + r9*8], r10
    
    # Move to next query
    add r9, 1
    jmp .query_loop
    
.done:
    ret
