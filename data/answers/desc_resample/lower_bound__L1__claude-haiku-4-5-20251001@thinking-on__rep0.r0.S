.globl lower_bound
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    xorq %r9, %r9           # r9 = query index (t = 0)
    
.query_loop:
    cmpq %rdx, %r9          # if t >= q
    jge .exit                # then exit
    
    movq (%rcx,%r9,8), %rax # rax = keys[t]
    
    xorq %r10, %r10         # r10 = left = 0
    movq %rdi, %r11         # r11 = right = n
    
.binary_search_loop:
    cmpq %r11, %r10         # if left >= right
    jge .binary_search_done  # then done with this query
    
    movq %r10, %r12
    addq %r11, %r12
    shrq $1, %r12           # r12 = (left + right) / 2
    
    movq (%rsi,%r12,8), %r13 # r13 = sorted[mid]
    cmpq %rax, %r13         # compare sorted[mid] with keys[t]
    jl .search_right        # if sorted[mid] < key, search right
    
    movq %r12, %r11         # else: right = mid
    jmp .binary_search_loop
    
.search_right:
    leaq 1(%r12), %r10      # left = mid + 1
    jmp .binary_search_loop
    
.binary_search_done:
    movq %r10, (%r8,%r9,8)  # idx[t] = left (the lower bound)
    
    incq %r9                # t++
    jmp .query_loop
    
.exit:
    retq
