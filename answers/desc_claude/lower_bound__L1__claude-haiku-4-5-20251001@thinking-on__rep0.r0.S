.globl lower_bound
lower_bound:
    # rdi = n (size of sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    xorq %r9, %r9           # t = 0
    
.query_loop:
    cmpq %rdx, %r9          # if (t >= q)
    jge .done
    
    movq (%rcx,%r9,8), %r10 # r10 = keys[t]
    
    # Binary search for keys[t] in sorted array
    xorq %r11, %r11         # left = 0
    movq %rdi, %r12         # right = n
    
.binary_search_loop:
    cmpq %r12, %r11         # if (left >= right)
    jge .binary_search_end
    
    movq %r11, %rax         # rax = left
    addq %r12, %rax         # rax = left + right
    shrq $1, %rax           # rax = mid = (left + right) / 2
    
    movq (%rsi,%rax,8), %rbx # rbx = sorted[mid]
    
    cmpq %rbx, %r10         # compare: r10 - rbx
    jle .search_left        # if sorted[mid] >= keys[t], search left
    
    # sorted[mid] < keys[t], search right half
    leaq 1(%rax), %r11      # left = mid + 1
    jmp .binary_search_loop
    
.search_left:
    movq %rax, %r12         # right = mid
    jmp .binary_search_loop
    
.binary_search_end:
    movq %r11, (%r8,%r9,8)  # idx[t] = left
    incq %r9                # t++
    jmp .query_loop
    
.done:
    ret
