.globl lower_bound
.text
lower_bound:
    # rdi = n (number of sorted elements)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # Return early if q == 0
    testq %rdx, %rdx
    jz .L_done
    
    xorq %r9, %r9  # r9 = t (query index)
    
.L_query_loop:
    # Check if t >= q
    cmpq %rdx, %r9
    jge .L_done
    
    # Load keys[t] into rax
    movq (%rcx,%r9,8), %rax
    
    # Initialize binary search bounds
    xorq %r10, %r10    # r10 = left = 0
    movq %rdi, %r11    # r11 = right = n
    
.L_binary_search:
    # Check if left >= right
    cmpq %r11, %r10
    jge .L_search_done
    
    # Compute mid = (left + right) / 2
    movq %r10, %r12
    addq %r11, %r12
    shrq $1, %r12
    
    # Load sorted[mid] into r13
    movq (%rsi,%r12,8), %r13
    
    # Compare sorted[mid] with keys[t]
    cmpq %rax, %r13
    jl .L_right_half
    
    # sorted[mid] >= keys[t], search left half (including mid)
    movq %r12, %r11
    jmp .L_binary_search
    
.L_right_half:
    # sorted[mid] < keys[t], search right half (after mid)
    leaq 1(%r12), %r10
    jmp .L_binary_search
    
.L_search_done:
    # Store result: idx[t] = left
    movq %r10, (%r8,%r9,8)
    
    # Process next query
    incq %r9
    jmp .L_query_loop
    
.L_done:
    ret
