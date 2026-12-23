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
    xorq %r9, %r9              # r9 = query index t
    
.query_loop:
    cmpq %rdx, %r9             # if t >= q, we're done
    jge .done
    
    # Load keys[t]
    movq (%rcx,%r9,8), %r10    # r10 = keys[t]
    
    # Binary search in sorted array for keys[t]
    # left = 0, right = n
    xorq %r11, %r11            # r11 = left
    movq %rdi, %r12            # r12 = right
    
.binary_search:
    cmpq %r12, %r11            # if left >= right, we found the position
    jge .search_done
    
    # mid = (left + right) / 2
    movq %r11, %r13
    addq %r12, %r13
    shrq $1, %r13              # r13 = mid
    
    # Load sorted[mid]
    movq (%rsi,%r13,8), %r14   # r14 = sorted[mid]
    
    # Compare sorted[mid] with keys[t]
    cmpq %r10, %r14            # if sorted[mid] >= keys[t]
    jge .search_left
    
    # sorted[mid] < keys[t], search right
    movq %r13, %r11
    addq $1, %r11              # left = mid + 1
    jmp .binary_search
    
.search_left:
    # sorted[mid] >= keys[t], search left
    movq %r13, %r12            # right = mid
    jmp .binary_search
    
.search_done:
    # r11 now contains the result (smallest i such that sorted[i] >= keys[t] or n)
    movq %r11, (%r8,%r9,8)     # idx[t] = r11
    
    # Move to next query
    addq $1, %r9
    jmp .query_loop
    
.done:
    ret
