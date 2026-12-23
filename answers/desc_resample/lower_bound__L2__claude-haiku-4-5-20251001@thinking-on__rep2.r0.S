.text
.globl lower_bound

lower_bound:
    # Arguments (System V x86-64):
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    
    xorq %r9, %r9           # r9 = query counter
    
.loop_queries:
    cmpq %rdx, %r9          # if counter >= q, return
    jge .return
    
    movq (%rcx,%r9,8), %r10 # r10 = keys[r9]
    
    # Binary search for lower_bound
    xorq %r11, %r11         # left = 0
    movq %rdi, %r12         # right = n
    
.binary_search:
    cmpq %r12, %r11         # if left >= right, done
    jge .search_done
    
    # Compute mid = (left + right) / 2
    movq %r11, %r13
    addq %r12, %r13
    shrq $1, %r13
    
    # Load sorted[mid] and compare with key
    movq (%rsi,%r13,8), %rax
    cmpq %r10, %rax         # compare sorted[mid] with key
    jl .search_right        # if sorted[mid] < key, search right
    
    # sorted[mid] >= key, search left half
    movq %r13, %r12         # right = mid
    jmp .binary_search
    
.search_right:
    # sorted[mid] < key, search right half
    leaq 1(%r13), %r11      # left = mid + 1
    jmp .binary_search
    
.search_done:
    # Store result: idx[r9] = left
    movq %r11, (%r8,%r9,8)
    
    incq %r9                # next query
    jmp .loop_queries
    
.return:
    ret
