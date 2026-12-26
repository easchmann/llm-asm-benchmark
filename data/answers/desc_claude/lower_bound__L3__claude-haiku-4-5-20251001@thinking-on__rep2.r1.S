.globl lower_bound
lower_bound:
    # Arguments (System V x86-64 ABI):
    # rdi = n (number of elements in sorted array)
    # rsi = pointer to sorted array
    # rdx = q (number of queries)
    # rcx = pointer to keys array
    # r8 = pointer to idx array (output)
    
    xorq %r9, %r9          # r9 = query index
    
.outer_loop:
    cmpq %rdx, %r9
    jge .done
    
    # Load current key
    movq (%rcx, %r9, 8), %rax
    
    # Initialize binary search bounds
    xorq %r10, %r10        # left = 0
    movq %rdi, %r11        # right = n
    
.binary_search:
    cmpq %r11, %r10
    jge .search_done
    
    # Calculate mid = left + (right - left) / 2
    movq %r11, %r12
    subq %r10, %r12
    shrq $1, %r12
    addq %r10, %r12
    
    # Get sorted[mid] and compare with key
    movq (%rsi, %r12, 8), %r13
    cmpq %rax, %r13
    jge .search_left
    
    # sorted[mid] < key, search right half
    leaq 1(%r12), %r10
    jmp .binary_search
    
.search_left:
    # sorted[mid] >= key, search left half
    movq %r12, %r11
    jmp .binary_search
    
.search_done:
    # Store result and move to next query
    movq %r10, (%r8, %r9, 8)
    incq %r9
    jmp .outer_loop
    
.done:
    ret
