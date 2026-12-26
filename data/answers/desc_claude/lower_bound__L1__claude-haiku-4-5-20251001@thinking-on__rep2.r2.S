.globl lower_bound
.text

lower_bound:
    # Save callee-saved registers that we'll use
    pushq %r12
    pushq %r13
    
    # rdi = n (number of elements in sorted)
    # rsi = sorted pointer
    # rdx = q (number of queries)
    # rcx = keys pointer
    # r8 = idx pointer (output)
    
    xorq %r9, %r9          # r9 = query index (t)
    
.query_loop:
    cmpq %rdx, %r9
    jge .done
    
    # Load keys[t]
    movq (%rcx,%r9,8), %rax
    
    # Binary search for lower_bound
    xorq %r10, %r10        # left = 0
    movq %rdi, %r11        # right = n
    
.binary_search:
    cmpq %r11, %r10
    jge .search_done
    
    # Calculate mid = (left + right) / 2
    movq %r10, %r12
    addq %r11, %r12
    shrq $1, %r12
    
    # Load sorted[mid]
    movq (%rsi,%r12,8), %r13
    
    # Compare sorted[mid] with keys[t]
    cmpq %rax, %r13
    jge .go_left
    
    # sorted[mid] < keys[t], search right half
    leaq 1(%r12), %r10
    jmp .binary_search
    
.go_left:
    # sorted[mid] >= keys[t], search left half (including mid)
    movq %r12, %r11
    jmp .binary_search
    
.search_done:
    # Store the result
    movq %r10, (%r8,%r9,8)
    
    # Move to next query
    addq $1, %r9
    jmp .query_loop
    
.done:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    ret
