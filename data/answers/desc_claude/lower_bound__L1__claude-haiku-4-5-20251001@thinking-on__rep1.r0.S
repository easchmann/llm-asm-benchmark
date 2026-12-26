.globl lower_bound
lower_bound:
    # System V AMD64 ABI parameters:
    # rdi = n (number of elements)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    xorq %r9, %r9           # r9 = t (query index)
    
.loop_queries:
    cmpq %rdx, %r9          # while t < q
    jge .done
    
    movq (%rcx, %r9, 8), %r10   # r10 = keys[t]
    
    # Binary search: left=0, right=n
    xorq %r11, %r11         # r11 = left
    movq %rdi, %r12         # r12 = right
    
.binary_search:
    cmpq %r12, %r11         # while left < right
    jge .store_result
    
    # mid = (left + right) >> 1
    movq %r11, %r13
    addq %r12, %r13
    shrq $1, %r13
    
    # if sorted[mid] < keys[t], search right half
    movq (%rsi, %r13, 8), %r14  # r14 = sorted[mid]
    cmpq %r10, %r14
    jl .search_right
    
    # sorted[mid] >= keys[t], search left half
    movq %r13, %r12         # right = mid
    jmp .binary_search
    
.search_right:
    lea 1(%r13), %r11       # left = mid + 1
    jmp .binary_search
    
.store_result:
    movq %r11, (%r8, %r9, 8)    # idx[t] = left
    incq %r9                # t++
    jmp .loop_queries
    
.done:
    ret
