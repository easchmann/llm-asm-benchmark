.globl lower_bound
.type lower_bound, @function
lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8 = idx
    
    # Save callee-saved registers
    push %r12
    push %r13
    
    # Outer loop counter t
    xor %r9, %r9            # t = 0
    
.outer_loop:
    cmp %rdx, %r9           # if (t >= q)
    jge .done
    
    # Get keys[t]
    mov (%rcx, %r9, 8), %r10   # r10 = keys[t]
    
    # Binary search
    xor %r11, %r11          # lo = 0
    mov %rdi, %r12          # hi = n
    
.binary_search:
    cmp %r12, %r11          # if (lo < hi)
    jge .binary_search_done
    
    # mid = lo + (hi - lo) / 2
    mov %r12, %rax          # rax = hi
    sub %r11, %rax          # rax = hi - lo
    shr $1, %rax            # rax = (hi - lo) / 2
    add %r11, %rax          # rax = lo + (hi - lo) / 2 = mid
    
    # Check if sorted[mid] < keys[t]
    mov (%rsi, %rax, 8), %r13  # r13 = sorted[mid]
    cmp %r10, %r13          # if (sorted[mid] < keys[t])
    jge .else_branch        # jump to else if sorted[mid] >= keys[t]
    
    # lo = mid + 1
    lea 1(%rax), %r11       # r11 = rax + 1
    jmp .binary_search
    
.else_branch:
    # hi = mid
    mov %rax, %r12
    jmp .binary_search
    
.binary_search_done:
    # idx[t] = lo
    mov %r11, (%r8, %r9, 8)
    
    # t++
    inc %r9
    jmp .outer_loop
    
.done:
    # Restore callee-saved registers
    pop %r13
    pop %r12
    ret
