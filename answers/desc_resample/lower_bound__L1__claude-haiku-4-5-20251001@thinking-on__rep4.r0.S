.globl lower_bound
.type lower_bound, @function
lower_bound:
    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8 = idx
    
    xorq %r9, %r9           # %r9 = query index (t) = 0
    
.loop_queries:
    cmpq %rdx, %r9          # if t >= q, exit
    jge .done
    
    # Binary search for keys[t]
    movq (%rcx,%r9,8), %r10  # %r10 = keys[t]
    
    xorq %r11, %r11         # %r11 = left = 0
    movq %rdi, %r12         # %r12 = right = n
    
.binary_search:
    cmpq %r12, %r11         # if left >= right, done
    jge .bs_done
    
    # mid = (left + right) / 2
    movq %r11, %r13
    addq %r12, %r13
    shrq $1, %r13           # %r13 = mid
    
    # if sorted[mid] < keys[t], left = mid + 1; else right = mid
    movq (%rsi,%r13,8), %rax  # %rax = sorted[mid]
    cmpq %r10, %rax
    jl .bs_left
    
    # sorted[mid] >= keys[t], so right = mid
    movq %r13, %r12
    jmp .binary_search
    
.bs_left:
    # sorted[mid] < keys[t], so left = mid + 1
    leaq 1(%r13), %r11
    jmp .binary_search
    
.bs_done:
    # %r11 is now the lower bound
    movq %r11, (%r8,%r9,8)
    
    incq %r9
    jmp .loop_queries
    
.done:
    ret
