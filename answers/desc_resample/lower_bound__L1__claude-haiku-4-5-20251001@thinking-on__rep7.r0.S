.globl lower_bound
lower_bound:
    # Arguments:
    # rdi = n (size of sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to query keys array)
    # r8 = idx (pointer to output indices array)
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    
    # r9 = query loop counter
    xorq %r9, %r9
    
.query_loop:
    # Check if all queries processed
    cmpq %rdx, %r9
    jge .return_pop
    
    # Load current key: r10 = keys[r9]
    movq (%rcx, %r9, 8), %r10
    
    # Initialize binary search:
    # r11 = left = 0
    xorq %r11, %r11
    # rax = right = n
    movq %rdi, %rax
    
.binary_search:
    # Check binary search termination: left >= right
    cmpq %rax, %r11
    jge .binary_search_done
    
    # Compute mid = (left + right) / 2
    leaq (%r11, %rax), %r12
    shrq $1, %r12
    
    # Load sorted[mid]
    movq (%rsi, %r12, 8), %r13
    
    # Compare key with sorted[mid]
    cmpq %r13, %r10
    jle .search_left
    
    # sorted[mid] < key: search right half
    # Set left = mid + 1
    leaq 1(%r12), %r11
    jmp .binary_search
    
.search_left:
    # sorted[mid] >= key: search left half
    # Set right = mid
    movq %r12, %rax
    jmp .binary_search
    
.binary_search_done:
    # Store result: idx[r9] = left
    movq %r11, (%r8, %r9, 8)
    
    # Process next query
    incq %r9
    jmp .query_loop
    
.return_pop:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    ret
