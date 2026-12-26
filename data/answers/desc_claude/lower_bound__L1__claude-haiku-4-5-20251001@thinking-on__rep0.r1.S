.globl lower_bound
lower_bound:
    pushq %rbx              # Save rbx (callee-saved)
    
    xorq %r9, %r9           # t = 0
    
.query_loop:
    cmpq %rdx, %r9          # if (t >= q)
    jge .done_pop
    
    movq (%rcx,%r9,8), %r10 # r10 = keys[t]
    
    # Binary search: r11 = left, rax = right, rbx = mid
    xorq %r11, %r11         # left = 0
    movq %rdi, %rax         # right = n
    
.binary_search_loop:
    cmpq %rax, %r11         # if (left >= right)
    jge .binary_search_end
    
    movq %r11, %rbx         # rbx = left
    addq %rax, %rbx         # rbx = left + right
    shrq $1, %rbx           # rbx = mid
    
    cmpq %r10, (%rsi,%rbx,8) # compare: sorted[mid] - keys[t]
    jge .search_left        # if sorted[mid] >= keys[t], search left
    
    # sorted[mid] < keys[t], search right half
    leaq 1(%rbx), %r11      # left = mid + 1
    jmp .binary_search_loop
    
.search_left:
    movq %rbx, %rax         # right = mid
    jmp .binary_search_loop
    
.binary_search_end:
    movq %r11, (%r8,%r9,8)  # idx[t] = left
    incq %r9                # t++
    jmp .query_loop
    
.done_pop:
    popq %rbx               # Restore rbx
    ret
