.globl lower_bound
lower_bound:
    # rdi = n (size of sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    xorq %r9, %r9                   # r9 = 0 (key index)
    
.loop_keys:
    cmpq %rdx, %r9                  # if r9 >= q
    jge .done
    
    movq (%rcx, %r9, 8), %rax       # rax = keys[r9]
    
    # Binary search: left = 0, right = n
    xorq %r10, %r10                 # r10 = 0 (left)
    movq %rdi, %r11                 # r11 = n (right)
    
.binary_search:
    cmpq %r11, %r10                 # if left >= right
    jge .bs_done
    
    # mid = (left + right) / 2
    movq %r10, %r12
    addq %r11, %r12
    shrq $1, %r12
    
    movq (%rsi, %r12, 8), %r13      # r13 = sorted[r12]
    
    # Compare sorted[mid] with keys[r9]
    cmpq %rax, %r13
    jge .search_left                # if sorted[mid] >= keys[r9]
    
    # sorted[mid] < keys[r9], search right half
    leaq 1(%r12), %r10              # left = mid + 1
    jmp .binary_search
    
.search_left:
    # sorted[mid] >= keys[r9], search left half
    movq %r12, %r11                 # right = mid
    jmp .binary_search
    
.bs_done:
    # Store result: idx[r9] = left
    movq %r10, (%r8, %r9, 8)
    
    # Move to next key
    incq %r9
    jmp .loop_keys
    
.done:
    ret
