.globl lower_bound
lower_bound:
    # Arguments (System V x86-64):
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8 = idx
    
    # Save callee-saved registers we'll use
    pushq %r12
    pushq %r13
    pushq %r14
    
    xorq %r9, %r9        # t = 0
    
.L_outer_loop:
    cmpq %rdx, %r9
    jge .L_done
    
    movq (%rcx,%r9,8), %r10  # r10 = keys[t]
    
    xorq %r11, %r11      # lo = 0
    movq %rdi, %r12      # hi = n
    
.L_inner_loop:
    cmpq %r12, %r11
    jge .L_binary_search_done
    
    # mid = lo + (hi - lo) / 2
    movq %r12, %r13
    subq %r11, %r13      # r13 = hi - lo
    shrq $1, %r13        # r13 = (hi - lo) / 2
    addq %r11, %r13      # r13 = mid
    
    movq (%rsi,%r13,8), %r14  # r14 = sorted[mid]
    
    cmpq %r10, %r14      # compare sorted[mid] with keys[t]
    jge .L_else
    
    # sorted[mid] < keys[t]: lo = mid + 1
    leaq 1(%r13), %r11
    jmp .L_inner_loop
    
.L_else:
    # sorted[mid] >= keys[t]: hi = mid
    movq %r13, %r12
    jmp .L_inner_loop
    
.L_binary_search_done:
    movq %r11, (%r8,%r9,8)  # idx[t] = lo
    
    addq $1, %r9
    jmp .L_outer_loop
    
.L_done:
    popq %r14
    popq %r13
    popq %r12
    ret
