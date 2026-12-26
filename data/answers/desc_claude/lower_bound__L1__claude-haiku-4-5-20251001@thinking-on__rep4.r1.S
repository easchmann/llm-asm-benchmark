.globl lower_bound

lower_bound:
    pushq %r12
    pushq %r13
    
    xorq %r9, %r9           # t = 0
    
.loop_queries:
    cmpq %rdx, %r9          # if t >= q, exit
    jge .done
    
    movq (%rcx, %r9, 8), %rax   # rax = keys[t]
    xorq %r10, %r10         # left = 0
    movq %rdi, %r11         # right = n
    
.binary_search:
    cmpq %r11, %r10         # if left >= right, done
    jge .binary_search_done
    
    # mid = left + (right - left) / 2
    movq %r11, %r12
    subq %r10, %r12
    shrq $1, %r12
    addq %r10, %r12
    
    movq (%rsi, %r12, 8), %r13  # r13 = sorted[mid]
    
    cmpq %rax, %r13         # if sorted[mid] >= keys[t]
    jge .mid_ge_key
    
    leaq 1(%r12), %r10      # left = mid + 1
    jmp .binary_search
    
.mid_ge_key:
    movq %r12, %r11         # right = mid
    jmp .binary_search
    
.binary_search_done:
    movq %r10, (%r8, %r9, 8)    # idx[t] = left
    
    incq %r9
    jmp .loop_queries
    
.done:
    popq %r13
    popq %r12
    ret
