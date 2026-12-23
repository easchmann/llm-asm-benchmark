.globl lower_bound

lower_bound:
    pushq %r12
    pushq %r13
    
    xorq %r9, %r9           # r9 = t (query counter) = 0
    
.L_query_loop:
    cmpq %rdx, %r9
    jge .L_done
    
    movq (%rcx, %r9, 8), %rax   # rax = keys[t]
    
    xorq %r10, %r10         # r10 = lo = 0
    movq %rdi, %r11         # r11 = hi = n
    
.L_binary_search:
    cmpq %r11, %r10
    jge .L_store
    
    # mid = lo + (hi - lo) / 2
    movq %r11, %r12
    subq %r10, %r12
    shrq $1, %r12
    addq %r10, %r12
    
    movq (%rsi, %r12, 8), %r13  # r13 = sorted[mid]
    
    cmpq %rax, %r13
    jge .L_adjust_high
    
    # sorted[mid] < keys[t]: lo = mid + 1
    leaq 1(%r12), %r10
    jmp .L_binary_search
    
.L_adjust_high:
    # sorted[mid] >= keys[t]: hi = mid
    movq %r12, %r11
    jmp .L_binary_search
    
.L_store:
    movq %r10, (%r8, %r9, 8)    # idx[t] = lo
    
    incq %r9
    jmp .L_query_loop
    
.L_done:
    popq %r13
    popq %r12
    ret
