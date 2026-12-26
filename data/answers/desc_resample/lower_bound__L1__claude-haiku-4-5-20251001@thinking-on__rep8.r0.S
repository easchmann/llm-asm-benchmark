.globl lower_bound
lower_bound:
    # Arguments (System V x86-64 ABI):
    # %rdi = n (size of sorted array)
    # %rsi = sorted (pointer)
    # %rdx = q (number of queries)
    # %rcx = keys (pointer)
    # %r8 = idx (output pointer)
    
    pushq %r12
    pushq %r13
    
    xorq %r9, %r9           # t = 0 (query counter)
    
.query_loop:
    cmpq %rdx, %r9          # if t >= q
    jge .done                # exit
    
    movq (%rcx, %r9, 8), %r10   # %r10 = keys[t]
    
    # Binary search: find smallest i where sorted[i] >= keys[t]
    xorq %r11, %r11         # left = 0
    movq %rdi, %r12         # right = n
    
.binary_search_loop:
    cmpq %r12, %r11         # while left < right
    jge .binary_search_done
    
    # mid = (left + right) / 2
    movq %r11, %r13
    addq %r12, %r13
    shrq $1, %r13
    
    movq (%rsi, %r13, 8), %r14  # %r14 = sorted[mid]
    
    cmpq %r10, %r14         # if sorted[mid] < keys[t]
    jl .search_right        # search right half
    
    # sorted[mid] >= keys[t], search left half (including mid)
    movq %r13, %r12         # right = mid
    jmp .binary_search_loop
    
.search_right:
    leaq 1(%r13), %r11      # left = mid + 1
    jmp .binary_search_loop
    
.binary_search_done:
    movq %r11, (%r8, %r9, 8)    # idx[t] = left
    
    incq %r9                # t++
    jmp .query_loop
    
.done:
    popq %r13
    popq %r12
    retq
