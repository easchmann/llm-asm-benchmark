.section .text
.globl lower_bound

lower_bound:
    # Arguments:
    # rdi = n (number of elements in sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    xorq %r9, %r9              # r9 = query index t
    
.query_loop:
    cmpq %rdx, %r9             # if t >= q, we're done
    jge .done
    
    # Load keys[t]
    movq (%rcx,%r9,8), %r10    # r10 = keys[t]
    
    # Binary search in sorted array for keys[t]
    # left = 0, right = n
    xorq %r11, %r11            # r11 = left
    movq %rdi, %rax            # rax = right
    
.binary_search:
    cmpq %rax, %r11            # if left >= right, we found the position
    jge .search_done
    
    # mid = (left + right) / 2
    movq %r11, %r10            # r10 = left
    addq %rax, %r10            # r10 = left + right
    shrq $1, %r10              # r10 = mid
    
    # Load sorted[mid]
    movq (%rsi,%r10,8), %r11   # r11 = sorted[mid]
    
    # Compare sorted[mid] with keys[t]
    cmpq (%rcx,%r9,8), %r11    # compare sorted[mid] with keys[t]
    jge .search_left
    
    # sorted[mid] < keys[t], search right
    addq $1, %r10              # r10 = mid + 1
    movq %r10, %r11            # left = mid + 1
    jmp .binary_search
    
.search_left:
    # sorted[mid] >= keys[t], search left
    movq %r10, %rax            # right = mid
    jmp .binary_search
    
.search_done:
    # r11 now contains the result
    movq %r11, (%r8,%r9,8)     # idx[t] = r11
    
    # Move to next query
    addq $1, %r9
    jmp .query_loop
    
.done:
    ret
