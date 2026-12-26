.globl lower_bound
lower_bound:
    # Arguments (System V x86-64 ABI):
    # rdi = n (number of elements in sorted array)
    # rsi = pointer to sorted array
    # rdx = q (number of queries)
    # rcx = pointer to keys array
    # r8 = pointer to idx array (output)
    
    xor r9, r9          # r9 = query index
    
.outer_loop:
    cmp r9, rdx
    jge .done
    
    # Load current key
    mov rax, [rcx + r9*8]
    
    # Initialize binary search bounds
    xor r10, r10        # left = 0
    mov r11, rdi        # right = n
    
.binary_search:
    cmp r10, r11
    jge .search_done
    
    # Calculate mid = left + (right - left) / 2
    mov r12, r11
    sub r12, r10
    shr r12, 1
    add r12, r10
    
    # Get sorted[mid] and compare with key
    mov r13, [rsi + r12*8]
    cmp r13, rax
    jge .search_left
    
    # sorted[mid] < key, search right half
    lea r10, [r12 + 1]
    jmp .binary_search
    
.search_left:
    # sorted[mid] >= key, search left half
    mov r11, r12
    jmp .binary_search
    
.search_done:
    # Store result and move to next query
    mov [r8 + r9*8], r10
    inc r9
    jmp .outer_loop
    
.done:
    ret
